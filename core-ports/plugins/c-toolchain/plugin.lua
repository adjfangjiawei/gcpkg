-- Core C/C++ toolchain plugin activation (`core-ports/plugins/c-toolchain/plugin.lua`).
-- Owns ALL C/C++ compiler/linker/stdlib/triplet/compdb/inject/ELF concerns so the
-- microkernel (`lua/gcpkg/`) contains ZERO C/C++/compiler/stdlib/ISA logic.
local M = {}

function M.activate(bus, dir, portId)
    -- 1. Register lazy modules for 100% backwards-compatible `require("gcpkg.*")`
    bus.register_module("gcpkg.cxx_abi_rules", dir .. "/cxx_abi_rules.lua", dir)
    bus.register_module("gcpkg.platform", dir .. "/platform.lua", dir)
    bus.register_module("gcpkg.elf", dir .. "/elf.lua", dir)
    bus.register_module("gcpkg.host_facts", dir .. "/host_facts.lua", dir)
    bus.register_module("gcpkg.tools", dir .. "/tools.lua", dir)
    bus.register_module("gcpkg.toolchain", dir .. "/toolchain.lua", dir)
    bus.register_module("gcpkg.triplet", dir .. "/triplet.lua", dir)
    bus.register_module("gcpkg.compat", dir .. "/compat.lua", dir)
    bus.register_module("gcpkg.compdb", dir .. "/compdb.lua", dir)
    bus.register_module("gcpkg.inject", dir .. "/inject.lua", dir)

    -- 2. Register C/C++ config keys & feature metadata keys from declarative `features.yaml`
    local yaml = require("gcpkg.yaml")
    local fmeta = yaml.parse_file(dir .. "/features.yaml") or {}
    local pmeta = type(fmeta.plugin) == "table" and fmeta.plugin or {}

    bus.register_hook("config_keys", function()
        local keys = {}
        for _, k in ipairs(pmeta.config_keys or {}) do keys[#keys + 1] = tostring(k) end
        local pathKeys = {}
        for _, k in ipairs(pmeta.path_keys or {}) do pathKeys[tostring(k)] = true end
        local okTc, tc = pcall(require, "gcpkg.toolchain")
        if okTc and tc and type(tc.config_keys) == "function" then
            local drvKeys, drvPathKeys = tc.config_keys()
            for k in pairs(drvKeys or {}) do keys[#keys + 1] = k end
            for k, v in pairs(drvPathKeys or {}) do if v then pathKeys[k] = true end end
        end
        return { keys = keys, path_keys = pathKeys }
    end, 50, "c-toolchain-config-keys")

    bus.register_hook("config_validate", function(key, val)
        local okTc, tc = pcall(require, "gcpkg.toolchain")
        if okTc and tc and type(tc.validate_config) == "function" then
            tc.validate_config(key, val)
        end
    end, 50, "c-toolchain-config-validate")

    bus.register_hook("feature_meta_keys", function()
        return pmeta.feature_meta_keys or {}
    end, 50, "c-toolchain-meta-keys")

    -- 3. Register exec environment augmentation hook (so `lua/gcpkg/exec.lua` has ZERO toolchain imports)
    bus.register_hook("exec_env", function(env, opts)
        if opts and opts.toolchain == false then return nil end
        if type(env) == "table" and (
            (type(env.GCPKG_LINKER) == "string" and env.GCPKG_LINKER ~= "") or
            (type(env.GCPKG_COMPILER_FLAGS) == "string" and env.GCPKG_COMPILER_FLAGS ~= "") or
            (type(env.GCPKG_CC_REAL) == "string" and env.GCPKG_CC_REAL ~= "")
        ) then
            return nil
        end
        local okTc, tc = pcall(require, "gcpkg.toolchain")
        if okTc and tc and type(tc.env) == "function" then
            local okE, extra = pcall(tc.env, env)
            if okE and type(extra) == "table" then return extra end
        end
        return nil
    end, 50, "c-toolchain-exec-env")

    -- 4. Register dynamic C++ runtime ABI axis on pure microkernel `gcpkg.abi`
    local abi = require("gcpkg.abi")
    abi.register_axis("cxx_runtime", {
        priority = 20,
        normalize = function(raw, hostFacts, profile)
            local cxxRules = require("gcpkg.cxx_abi_rules")
            local osName = profile.os or (hostFacts and hostFacts.os) or "linux"
            local std = raw.cxx_stdlib or raw.stdlib or (hostFacts and hostFacts.cxx_stdlib) or cxxRules.default_cxx_stdlib_for_os(osName)
            local okTc, tc = pcall(require, "gcpkg.toolchain")
            if okTc and tc and type(tc.stdlib_aliases) == "function" then
                local aliases = tc.stdlib_aliases()
                if aliases[tostring(std):lower()] then std = aliases[tostring(std):lower()] end
            end
            profile.cxx_stdlib = tostring(std)
            local rt = (cxxRules.rules().stdlib_runtimes or {})[profile.cxx_stdlib]
            if rt and rt.has_sub_abi then
                profile.cxx11_abi = tonumber(raw.cxx11_abi) or 1
            else
                profile.cxx11_abi = nil
            end
            if raw.backend and tostring(raw.backend) ~= "" then
                profile.backend = tostring(raw.backend)
            elseif okTc and tc and type(tc.select_backend_for_abi) == "function" then
                local autoB = tc.select_backend_for_abi(profile.libc, profile.libc_version, hostFacts and hostFacts.libc_version)
                profile.backend = autoB or tc.default_backend()
            end
        end,
        slot_tag = function(profile, surface, ctx)
            if surface == "header" or surface == "tool" then return nil end
            local cxxRules = require("gcpkg.cxx_abi_rules")
            local parts = {}
            if surface == "cxx" then
                local defStd = cxxRules.default_cxx_stdlib_for_os(profile.os)
                if profile.cxx_stdlib and profile.cxx_stdlib ~= defStd then
                    parts[#parts + 1] = profile.cxx_stdlib:gsub("%+", "x")
                end
                if profile.cxx11_abi ~= nil and tonumber(profile.cxx11_abi) == 0 then
                    parts[#parts + 1] = "abi0"
                end
            end
            local okTc, tc = pcall(require, "gcpkg.toolchain")
            local defBackend = (okTc and tc and tc.default_backend) and tc.default_backend() or "clang"
            if profile.backend and profile.backend ~= defBackend then
                parts[#parts + 1] = profile.backend
            end
            return #parts > 0 and table.concat(parts, "-") or nil
        end,
        format_profile = function(profile)
            local parts = {}
            if profile.os and profile.arch then parts[#parts + 1] = profile.os .. "/" .. profile.arch end
            if profile.libc then
                parts[#parts + 1] = "libc=" .. tostring(profile.libc) .. (profile.libc_version and ("@" .. profile.libc_version) or "")
            end
            if profile.cxx_stdlib then parts[#parts + 1] = "cxx_stdlib=" .. tostring(profile.cxx_stdlib) end
            if profile.cxx11_abi ~= nil then parts[#parts + 1] = "cxx11_abi=" .. tostring(profile.cxx11_abi) end
            if profile.isa then parts[#parts + 1] = "isa=" .. tostring(profile.isa) end
            if profile.backend then parts[#parts + 1] = "backend=" .. tostring(profile.backend) end
            return table.concat(parts, ", ")
        end,
        compare_host = function(manifest, targetHost, opts, helpers)
            -- Native compiled `.so` plugin safety guard: if the running host `gcpkg` executable
            -- links one C++ runtime (e.g. libstdc++) and a prebuilt `.so` plugin links a DIFFERENT
            -- C++ runtime (e.g. libc++), reject to prevent allocator/exception ABI corruption!
            if opts and opts.plugin_check and type(opts.host_exe_audit) == "table" then
                local hostRts = opts.host_exe_audit.cxx_runtimes or {}
                local audit = manifest.binary_audit or manifest.elf_audit or {}
                local binRts = audit.cxx_runtimes or {}
                if #hostRts == 1 and #binRts > 0 then
                    for _, brt in ipairs(binRts) do
                        if brt ~= hostRts[1] then
                            helpers.fail("E_PLUGIN_CXX_STDLIB_CONFLICT",
                                "native plugin links C++ runtime '" .. brt .. "' != running gcpkg host '" .. hostRts[1] .. "'")
                        end
                    end
                end
            end
            return false
        end,
    })

    -- 5. CLI prepare hook: configure triplet + toolchain from CLI / workspace / user config
    bus.register_hook("cli_prepare", function(o, env)
        local util = require("gcpkg.util")
        local config = require("gcpkg.config")
        local toolchain = require("gcpkg.toolchain")
        local tripletMod = require("gcpkg.triplet")
        local roots = env.roots or {}
        local py = env.project_yaml or {}
        local wy = env.workspace_yaml or {}
        if o.triplet and o.triplet ~= "" then
            tripletMod.set_cli(o.triplet)
        end
        local activeTriplet = tripletMod.active({ triplet = o.triplet or py.triplet or wy.triplet })
        local tripletPreset = tripletMod.preset(activeTriplet, roots)
        local mergedProjAbi = util.merge(
            type(wy.abi) == "table" and wy.abi or {},
            type(py.abi) == "table" and py.abi or {}
        )
        toolchain.configure({
            cc = o.cc, cxx = o.cxx, ld = o.ld or o.linker,
            target = o.target, triple = o.triple,
            sysroot = o.sysroot, cross_prefix = o.cross_prefix,
            driver_opts = o.driver_opts,
            libc = o.libc, libc_version = o.libc_version,
            cxx_stdlib = o.cxx_stdlib or o.stdlib, cxx11_abi = o.cxx11_abi,
            isa = o.isa, gpu_arch = o.gpu_arch,
            numa = o.numa, abi_extra = o.abi_extra,
            abi_backend = o.abi_backend,
            triplet_preset = tripletPreset,
            triplet_cli = tripletMod.is_cli_selected(),
            project = util.merge(config.toolchain_block(wy), config.toolchain_block(py)),
            project_abi = mergedProjAbi,
            user = config.read_toolchain(),
            state_dir = env.store and env.store.root,
        })
    end, 60, "c-toolchain-cli-prepare")

    -- 6. CLI fallback hook for registered toolchain drivers (`gcpkg clang ...`, `gcpkg gcc ...`, `gcpkg zig ...`)
    bus.register_hook("cli_fallback_command", function(cmd, o, cfg)
        local tc = require("gcpkg.toolchain")
        return tc.driver_cli(cmd, o, cfg)
    end, 50, "c-toolchain-driver-cli")

    -- 7. Register C/C++ toolchain & ABI CLI commands
    bus.register_command("toolchain", function()
        local tc = require("gcpkg.toolchain")
        tc.validate()
        tc.describe()
        return 0
    end, { group = "Toolchain", usage = "gcpkg toolchain", help = "show selected compilers + cross & ABI settings", port_id = portId })

    bus.register_command("triplet", function(o)
        local triplet = require("gcpkg.triplet")
        local config = require("gcpkg.config")
        local log = require("gcpkg.log")
        local sub = o.positional[2] or "show"
        if sub == "list" then
            for _, n in ipairs(triplet.list()) do
                print(string.format("  %-24s %s", n, (triplet.spec(n) or {}).description or ""))
            end
        elseif sub == "use" then
            local n = o.positional[3]
            if not n then error("triplet use needs a name") end
            triplet.set_active(n)
            log.step("triplet set to " .. n .. " (config: " .. config.path() .. ")")
        elseif sub == "new" then
            local n = o.positional[3]
            if not n then error("triplet new needs a name") end
            log.step("triplet file: " .. triplet.create(n))
        else
            local n = o.positional[3] or triplet.active(o)
            triplet.ensure({ triplet = n })
            print(triplet.describe(n))
        end
        return 0
    end, { group = "Toolchain", usage = "gcpkg triplet [list|use|new|show]", help = "inspect or switch target platform triplet plugins", port_id = portId })

    bus.register_command("env", function()
        local hfMod = require("gcpkg.host_facts")
        local tc = require("gcpkg.toolchain")
        local abiMod = require("gcpkg.abi")
        local log = require("gcpkg.log")
        local facts = hfMod.collect()
        log.step("host environment profile:")
        for line in hfMod.format_summary(facts):gmatch("[^\r\n]+") do
            log.info("  " .. line)
        end
        local prof = tc.abi_profile(facts)
        log.step("active ABI target:")
        log.info("  " .. abiMod.format_profile(prof))
        return 0
    end, { group = "Toolchain", usage = "gcpkg env", help = "probe host environment & active ABI profile", port_id = portId })

    bus.register_command("audit", function(o, cfg, env)
        local util = require("gcpkg.util")
        local fs = require("gcpkg.fs")
        local storeMod = require("gcpkg.store")
        local hfMod = require("gcpkg.host_facts")
        local compatMod = require("gcpkg.compat")
        local tc = require("gcpkg.toolchain")
        local ws = require("gcpkg.workspace")
        local log = require("gcpkg.log")
        local st = cfg.store
        local facts = hfMod.collect()
        local dir = o.positional[2] and util.abs(o.positional[2]) or env.project_dir
        local prevTc = nil
        if dir and fs.isfile(util.join(dir, "gcpkg.yaml")) then
            local dy = ws.read_yaml(util.join(dir, "gcpkg.yaml")) or {}
            prevTc = tc.with_project_abi(dy.abi, dy.toolchain)
        end
        local activeAbi = tc.abi_profile(facts)
        local nodes = {}
        local label = "store " .. st.root
        if dir and fs.isfile(util.join(dir, "gcpkg.lock")) then
            label = "project " .. dir
            local locked = ws.read_lock(dir)
            for _, r in ipairs((locked and locked.resolved) or {}) do
                local m = r.key and storeMod.read_manifest(st, r.key) or nil
                nodes[#nodes + 1] = m or r
            end
        else
            for _, k in ipairs(storeMod.list_manifests(st)) do
                local m = storeMod.read_manifest(st, k)
                if m then nodes[#nodes + 1] = m end
            end
        end
        local rep = compatMod.check_graph(nodes, activeAbi, facts, { project_name = label })
        if prevTc ~= nil then tc.restore(prevTc) end
        if rep.ok and #(rep.warnings or {}) == 0 then
            log.step("audit OK: " .. #nodes .. " package(s) checked against " .. label)
            return 0
        end
        print(compatMod.format_report(rep, "audit " .. label))
        return rep.ok and 0 or 1
    end, { group = "Toolchain", usage = "gcpkg audit [DIR]", help = "run Gate-1 ABI/version/compiler compatibility audit", port_id = portId })

    bus.register_command("compdb", function(o, cfg, env)
        local paths = require("gcpkg.paths")
        local pdir = env.resolve_project_dir(o)
        paths.allow_root(pdir)
        require("gcpkg.project").build(pdir, cfg, {
            skip_build = true, system = o.system, systems = o.systems, cmd = o.cmd,
        })
        return 0
    end, { group = "Build", usage = "gcpkg compdb [PROJECT_DIR]", help = "rebuild merged compilation database only", port_id = portId })

    bus.register_command("inject", function(o, cfg, env)
        local util = require("gcpkg.util")
        local paths = require("gcpkg.paths")
        local log = require("gcpkg.log")
        local pdir = env.resolve_project_dir(o)
        paths.allow_root(pdir)
        if o.out then paths.allow_root(util.abs(o.out)) end
        if o.build_dir then paths.allow_root(util.abs(o.build_dir)) end
        if o.install_prefix then paths.allow_root(util.abs(o.install_prefix)) end
        local injection = require("gcpkg.inject").from_lock(pdir, cfg, {
            out = o.out, install = o.install, system = o.system,
            systems = o.systems, build_dir = o.build_dir,
            install_prefix = o.install_prefix, compdb = o.compdb,
            workspace_root = o.workspace_root, project_name = o.project_name,
        })
        log.step("dependency injection written to " .. injection.dir)
        for _, k in ipairs(util.keys(injection.files or {})) do
            local p = injection.files[k]
            if type(p) == "string" and p ~= "" then
                log.info(string.format("  %-18s: %s", k, p))
            end
        end
        return 0
    end, { group = "Build", usage = "gcpkg inject [DIR] [--install]", help = "write build-system toolchain/env injection files", port_id = portId })
end

return M
