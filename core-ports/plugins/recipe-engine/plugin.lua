-- Core recipe-engine plugin activation (`core-ports/plugins/recipe-engine/plugin.lua`).
local M = {}

function M.activate(bus, dir, portId)
    -- 1. Register lazy modules for 100% backwards-compatible `require("gcpkg.*")`
    bus.register_module("gcpkg.port", dir .. "/port.lua", dir)
    bus.register_module("gcpkg.recipe", dir .. "/recipe.lua", dir)
    bus.register_module("gcpkg.options", dir .. "/options.lua", dir)
    bus.register_module("gcpkg.atomic", dir .. "/atomic.lua", dir)
    bus.register_module("gcpkg.port_helpers", dir .. "/port_helpers.lua", dir)
    bus.register_module("gcpkg.build_rules", dir .. "/build_rules.lua", dir)
    bus.register_module("gcpkg.channels", dir .. "/channels.lua", dir)
    bus.register_module("gcpkg.backends", dir .. "/backends.lua", dir)
    bus.register_module("gcpkg.detect", dir .. "/detect.lua", dir)
    bus.register_module("gcpkg.inner", dir .. "/inner.lua", dir)

    -- Dynamic `require("gcpkg.build.<sys>")` loader
    bus.register_module_prefix("gcpkg.build.", function(sysName)
        local br = require("gcpkg.build_rules")
        if sysName == "auto" then return br.auto() end
        return br.load(sysName)
    end)

    -- 2. Register port / recipe / inspection CLI commands
    bus.register_command("install", function(o, cfg, env)
        local port = require("gcpkg.port")
        local storeMod = require("gcpkg.store")
        local paths = require("gcpkg.paths")
        local log = require("gcpkg.log")
        local st = cfg.store
        local remoteStoreTarget = env.remote_store_target

        if not o.positional[2] then
            local ws = require("gcpkg.workspace")
            local fs = require("gcpkg.fs")
            local root = ws.find_root(o.dir or fs.cwd())
            if not root then
                error("install with no argument needs a gcpkg.yaml (run `gcpkg new DIR`)")
            end
            paths.allow_root(root)
            local ordered = ws.install_project(root, cfg)
            if remoteStoreTarget and type(ordered) == "table" and #ordered > 0 then
                local keys = {}
                for _, item in ipairs(ordered) do
                    if item.key then keys[#keys + 1] = item.key end
                end
                if #keys > 0 then
                    local relocateMod = require("gcpkg.relocate")
                    log.step("deploying " .. #keys .. " project package(s) to remote store " .. remoteStoreTarget.raw)
                    relocateMod.migrate(st.root, remoteStoreTarget.raw, {
                        packages = keys, pkgs = keys,
                        with_deps = not o.no_deps, with_gcpkg = o.with_gcpkg,
                        with_ports = not o.no_ports, with_src = o.with_src,
                        ssh_key = o.ssh_key, dry_run = o.dry_run, force_abi = o.force_abi,
                    })
                end
            end
            return 0
        end

        local installedKeys = {}
        for i = 2, #o.positional do
            local m = port.install_or_backend(o.positional[i], cfg)
            if m and m.key then
                installedKeys[#installedKeys + 1] = m.key
                log.info("manifest: " .. storeMod.manifest_path(st, m.key))
            end
        end
        if remoteStoreTarget and #installedKeys > 0 then
            local relocateMod = require("gcpkg.relocate")
            log.step("deploying " .. #installedKeys .. " package(s) (+ deps) to remote store " .. remoteStoreTarget.raw)
            local rep = relocateMod.migrate(st.root, remoteStoreTarget.raw, {
                packages = installedKeys, pkgs = installedKeys,
                with_deps = not o.no_deps, with_gcpkg = o.with_gcpkg,
                with_ports = not o.no_ports, with_src = o.with_src,
                ssh_key = o.ssh_key, dry_run = o.dry_run, force_abi = o.force_abi,
            })
            for _, w in ipairs(rep.warnings or {}) do log.warn("  " .. w) end
            for _, r in ipairs(rep.reinstall_required or {}) do
                log.warn(string.format("  REMOTE REBUILD/REINSTALL REQUIRED: %s [%s]",
                    r.key, table.concat(r.effects or {}, ", ")))
            end
            log.step(string.format("remote install complete: pushed %d store-portable package(s) to %s (%d require host install/rebuild)",
                #(rep.relocated or {}), remoteStoreTarget.raw, #(rep.reinstall_required or {})))
        end
        return 0
    end, { group = "Packages", usage = "gcpkg install [PORT@VERSION...]", help = "install one or more ports (or all deps of current project)", port_id = portId })

    bus.register_command("check", function(o, cfg)
        local util = require("gcpkg.util")
        local graph = require("gcpkg.graph")
        local log = require("gcpkg.log")
        local ports = graph.ports(cfg.ports)
        local problems = graph.validate(ports, o.requests, cfg.ports)
        for _, p in ipairs(problems) do log.warn("  " .. p) end
        if #problems > 0 then
            log.error(#problems .. " problem(s) found")
            return 1
        end
        log.step(#util.keys(ports) .. " ports OK (build.lua + features.yaml + resolvable deps)")
        return 0
    end, { group = "Registry", usage = "gcpkg check", help = "validate all ports (files + dependencies)", port_id = portId })

    bus.register_command("ports", function(o, cfg)
        local util = require("gcpkg.util")
        local graph = require("gcpkg.graph")
        local log = require("gcpkg.log")
        local ports = graph.ports(cfg.ports)
        local layers = graph.layers(ports, o.requests, cfg.ports)
        local names = util.keys(ports)
        table.sort(names, function(a, b)
            if layers[a] ~= layers[b] then return layers[a] < layers[b] end
            return a < b
        end)
        log.info(#names .. " ports (L0 = no gcpkg dependencies)")
        for _, n in ipairs(names) do
            local e = ports[n]
            local deps = {}
            for _, d in ipairs(graph.deps(e, o.requests, n)) do deps[#deps + 1] = graph.dep_name(d) end
            log.info(string.format("  L%-2d %-14s %-10s deps=[%s]%s", layers[n], n,
                (e.spec or {}).version or "?", table.concat(deps, ","),
                e.error and (" ERROR: " .. e.error) or ""))
        end
        return 0
    end, { group = "Registry", usage = "gcpkg ports", help = "list ports grouped by dependency layer", port_id = portId })

    bus.register_command("graph", function(o, cfg)
        local name = o.positional[2]
        if not name then error("graph needs a port name") end
        local graph = require("gcpkg.graph")
        local port = require("gcpkg.port")
        local log = require("gcpkg.log")
        local ports = graph.ports(cfg.ports)
        local order = graph.order(name, ports, o.requests, o.options, cfg.ports)
        local canon = port.resolve_name(name, cfg.ports)
        log.step("bottom-up build order for " .. canon .. (canon ~= name and (" (alias: " .. name .. ")") or "") .. ":")
        for i, n in ipairs(order) do log.info(string.format("  %2d. %s", i, n)) end
        return 0
    end, { group = "Registry", usage = "gcpkg graph PORT", help = "print bottom-up build order for a port", port_id = portId })

    bus.register_command("search", function(o, cfg)
        local util = require("gcpkg.util")
        local graph = require("gcpkg.graph")
        local log = require("gcpkg.log")
        local query = (o.positional[2] or ""):lower()
        local ports = graph.ports(cfg.ports)
        local hits = 0
        for _, n in ipairs(util.keys(ports)) do
            local s = ports[n].spec or {}
            local desc = tostring(s.description or "")
            local kind = tostring(s._recipe_kind or "custom")
            if query == "" or n:lower():find(query, 1, true)
               or desc:lower():find(query, 1, true) or kind:lower():find(query, 1, true) then
                hits = hits + 1
                log.info(string.format("  %-22s %-12s %-10s %s",
                    n, tostring(s.version or "?"), "[" .. kind .. "]", desc))
            end
        end
        log.step(hits .. " port(s) matched" .. (query ~= "" and (" '" .. query .. "'") or ""))
        return 0
    end, { group = "Registry", usage = "gcpkg search [QUERY]", help = "search ports by name, description or kind", port_id = portId })

    bus.register_command("info", function(o, cfg)
        local util = require("gcpkg.util")
        local port = require("gcpkg.port")
        local features = require("gcpkg.features")
        local optionsMod = require("gcpkg.options")
        local versionMod = require("gcpkg.version")
        local ws = require("gcpkg.workspace")
        local log = require("gcpkg.log")
        local name = o.positional[2]
        if not name then error("info needs a port name") end
        local dir, canon = port.find(name, cfg.ports)
        if not dir then error("port '" .. name .. "' not found") end
        local spec = port.load(dir)
        local fspec = port.features_file(dir) or {}
        local tmpl, tkind = versionMod.template_info(spec, fspec)
        log.step("port " .. (spec.name or canon) .. " @ " .. tostring(spec.version or "?") ..
                 (canon ~= name and (" (alias: " .. name .. ")") or ""))
        log.info("  dir         : " .. dir)
        log.info("  kind        : " .. tostring(spec._recipe_kind or "custom"))
        if fspec.executable then
            log.info("  executable  : true (run_mode=" .. tostring(fspec.run_mode or "task") .. ")")
        end
        if spec.description then log.info("  description : " .. tostring(spec.description)) end
        if spec.license then log.info("  license     : " .. tostring(spec.license)) end
        if spec.homepage then log.info("  homepage    : " .. tostring(spec.homepage)) end
        local deps, seenDep = {}, {}
        for _, list in ipairs({ spec.dependencies or {}, fspec.dependencies or {} }) do
            for _, d in ipairs(list) do
                local ds = ws.dep_string(d)
                if not seenDep[ds] then seenDep[ds] = true; deps[#deps + 1] = ds end
            end
        end
        log.info("  deps        : " .. (#deps > 0 and table.concat(deps, ", ") or "(none)"))
        if tmpl then log.info("  versions    : any version via [" .. tkind .. "] " .. tmpl) end
        local avail = util.keys(fspec.versions or {})
        if #avail > 0 then log.info("  pinned      : " .. table.concat(avail, ", ")) end
        print(features.describe(fspec.features or fspec, name))
        print(optionsMod.describe_manifest(fspec, name))
        return 0
    end, { group = "Registry", usage = "gcpkg info PORT", help = "show port metadata, options, features & versions", port_id = portId })

    bus.register_command("features", function(o)
        local port = require("gcpkg.port")
        local features = require("gcpkg.features")
        if not o.positional[2] then error("features needs a port name") end
        local dir = port.find(o.positional[2])
        if not dir then error("port '" .. o.positional[2] .. "' not found") end
        local spec = port.features_file(dir) or {}
        print(features.describe(spec.features or spec, o.positional[2]))
        return 0
    end, { group = "Registry", usage = "gcpkg features PORT", help = "list a port's YAML features", port_id = portId })

    local function show_channels(_, cfg)
        local log = require("gcpkg.log")
        for _, b in ipairs(require("gcpkg.backends").probe_all(cfg.ports)) do
            log.info(string.format("  %-12s %-8s %s", b.name, b.available and "ready" or "n/a", b.detail))
        end
        return 0
    end
    bus.register_command("backends", show_channels, { group = "Registry", usage = "gcpkg backends", help = "list registered install-channel plugin ports", port_id = portId })
    bus.register_command("channels", show_channels, { group = "Registry", usage = "gcpkg channels", help = "list registered install-channel plugin ports", port_id = portId })

    bus.register_command("systems", function(_, cfg)
        local log = require("gcpkg.log")
        local br = require("gcpkg.build_rules")
        for _, p in ipairs(br.ordered_plugins(cfg.ports)) do
            local kindTag = p.bootstrap and "bootstrap" or "plugin"
            local mk = (#(p.markers or {}) > 0) and (" markers=[" .. table.concat(p.markers, ",") .. "]") or ""
            log.info(string.format("  %-12s %-10s port=%s%s", p.name, kindTag, p.port, mk))
        end
        return 0
    end, { group = "Registry", usage = "gcpkg systems", help = "list registered build-system plugin ports", port_id = portId })

    bus.register_command("externals", function(_, cfg)
        local util = require("gcpkg.util")
        local graph = require("gcpkg.graph")
        local log = require("gcpkg.log")
        local ports = graph.ports(cfg.ports)
        local names = util.keys(ports)
        table.sort(names)
        local n = 0
        for _, name in ipairs(names) do
            local sdk = (ports[name].spec or {}).sdk
            if sdk then
                n = n + 1
                local set = gcpkg.sys.getenv(sdk.env or "") and "set" or "unset"
                local detail = sdk.url or sdk.description or ""
                if sdk.installer then detail = detail .. " | install: " .. sdk.installer end
                log.info(string.format("  %-16s %-28s %-6s %s", name, sdk.env or "?", set, detail))
            end
        end
        log.step(n .. " external SDK ports")
        return 0
    end, { group = "Registry", usage = "gcpkg externals", help = "list vendor SDK ports and required env vars", port_id = portId })

    bus.register_command("provider", function(o)
        local util = require("gcpkg.util")
        local config = require("gcpkg.config")
        local log = require("gcpkg.log")
        local action = o.positional[2] or "list"
        if action == "list" or action == "show" then
            local all = config.read_providers()
            local keys = util.keys(all)
            if #keys == 0 then
                log.info("  (no default providers configured; use `gcpkg provider set <port> <spec>`)")
            else
                for _, k in ipairs(keys) do
                    local p = all[k]
                    local spec = (p.name or k) .. (p.version and ("@" .. p.version) or "")
                    if p.features and #p.features > 0 then
                        spec = spec .. "[" .. table.concat(p.features, ",") .. "]"
                    end
                    log.info(string.format("  %-22s -> %s", k, spec))
                end
            end
            return 0
        elseif action == "set" then
            local pname, pspec = o.positional[3], o.positional[4]
            if not pname or not pspec then error("provider set needs <port> <spec>") end
            config.set_provider(pname, pspec)
            log.step("provider set: " .. pname .. " -> " .. pspec)
            return 0
        elseif action == "unset" or action == "remove" then
            local pname = o.positional[3]
            if not pname then error("provider unset needs <port>") end
            config.set_provider(pname, nil)
            log.step("provider unset: " .. pname)
            return 0
        end
        error("unknown provider action '" .. tostring(action) .. "' (expected list|set|unset)")
    end, { group = "Packages", usage = "gcpkg provider [list|set|unset]", help = "manage default dependency provider pins", port_id = portId })

    bus.register_command("doctor", function(_, cfg)
        local util = require("gcpkg.util")
        local fs = require("gcpkg.fs")
        local config = require("gcpkg.config")
        local log = require("gcpkg.log")
        log.info("gcpkg " .. (gcpkg.version or "") .. " | " .. gcpkg.sys.os() ..
                 "/" .. gcpkg.sys.arch() .. " | " .. gcpkg.sys.nproc() .. " cores")
        log.info("engine (GCPKG_SHARE): " .. gcpkg.sys.share())
        log.info("lua root            : " .. gcpkg.sys.lua_root())
        log.info("store               : " .. cfg.store.root)
        log.info("store source        : " .. (cfg.store.source or "default"))
        log.info("store config        : " .. config.path())
        local okPrx, proxy = pcall(require, "gcpkg.proxy")
        if okPrx and proxy then
            log.info("proxy               : " .. proxy.summary())
            local activeProxy = proxy.active()
            local okL, reason = proxy.check(activeProxy)
            if okL then log.info("proxy listener     : " .. reason)
            else log.warn("proxy listener     : " .. reason) end
        end
        log.info("ports roots         : " .. table.concat(cfg.ports, " : "))
        local wrapper = gcpkg.sys.wrapper_bin()
        log.info("compiler interceptor: " .. wrapper .. (fs.isfile(wrapper) and " [ok]" or " [MISSING]"))
        local okTc, tc = pcall(require, "gcpkg.toolchain")
        if okTc and tc then tc.describe() end
        local okTools, toolsMod = pcall(require, "gcpkg.tools")
        local checkTools = util.uniq(util.concat(
            (okTc and tc and tc.doctor_tools and tc.doctor_tools()) or {},
            (okTools and toolsMod and toolsMod.doctor_tools and toolsMod.doctor_tools(cfg.ports)) or {}
        ))
        for _, tool in ipairs(checkTools) do
            log.info(string.format("  %-12s %s", tool, gcpkg.have(tool) and "ok" or "missing"))
        end
        return 0
    end, { group = "Diagnostics", usage = "gcpkg doctor", help = "show runtime / store / toolchain / plugin status", port_id = portId })
end

return M
