-- gcpkg.bus -- Pure microkernel extension, service, hook, command, and module bus.
--
-- Microkernel contract:
--   Contains ZERO hardcoded capability names, domain subsystems, OS names,
--   compiler/build-system/channel names, or static YAML lookup tables.
--   All concrete capabilities live inside real, versioned plugin ports
--   (directories containing `build.lua` + `features.yaml` + `plugin.lua`) that
--   actively call `activate(bus, portDir)` to register their services, ABI axes,
--   hooks, CLI commands, and lazy `require("gcpkg.*")` module providers.
local M = {
    _services = {},      -- category -> { name -> { impl, priority, port_id, port_dir } }
    _hooks = {},         -- event -> { { fn, priority, name } ... }
    _commands = {},      -- cmd -> { handler, help, group, port_id }
    _modules = {},       -- modName -> loaderFn | filePath
    _prefixLoaders = {}, -- prefix -> fn(suffix) -> mod
    _activatedDirs = {}, -- dir -> true
    _activatedRoots = {},
    _discoveredPlugins = {},
    _defaultActivated = false,
    _hookVersion = 0,
    _installedRequire = false,
    _activating = false,
}

local function raw_join(a, b)
    a = tostring(a or ""):gsub("[/\\]+$", "")
    b = tostring(b or ""):gsub("^[/\\]+", "")
    if a == "" then return b end
    if b == "" then return a end
    return a .. "/" .. b
end

local function default_plugin_roots(explicitRoots)
    local out, seen = {}, {}
    local function add(r)
        if type(r) == "string" and r ~= "" and not seen[r] then
            seen[r] = true
            out[#out + 1] = r
        end
    end
    for _, r in ipairs(explicitRoots or {}) do add(r) end
    if gcpkg and gcpkg.sys then
        local envR = gcpkg.sys.getenv and gcpkg.sys.getenv("GCPKG_PORTS_DIR")
        if type(envR) == "string" and envR ~= "" then
            for seg in envR:gmatch("[^:;]+") do
                if seg ~= "" then add(seg) end
            end
        end
        local share = (gcpkg.sys.share and gcpkg.sys.share()) or gcpkg.share
        if type(share) == "string" and share ~= "" then
            add(raw_join(share, "core-ports"))
        end
        local cwd = gcpkg.sys.cwd and gcpkg.sys.cwd()
        if type(cwd) == "string" and cwd ~= "" then
            add(raw_join(cwd, "core-ports"))
        end
    end
    return out
end

-- ---------------------------------------------------------------- Services ---

function M.register_service(category, name, impl, opts)
    opts = opts or {}
    assert(type(category) == "string" and category ~= "", "bus.register_service: category required")
    assert(type(name) == "string" and name ~= "", "bus.register_service: name required")
    assert(impl ~= nil, "bus.register_service: implementation required")
    M._services[category] = M._services[category] or {}
    M._services[category][name] = {
        name = name,
        impl = impl,
        priority = tonumber(opts.priority) or (type(impl) == "table" and tonumber(impl.priority)) or 50,
        port_id = opts.port_id,
        port_dir = opts.port_dir,
        meta = opts.meta or {},
    }
    return impl
end

function M.unregister_service(category, name)
    if M._services[category] then
        M._services[category][name] = nil
    end
end

local function configured_preference(category, opts)
    if type(opts) == "table" and type(opts.provider) == "string" and opts.provider ~= "" then
        return opts.provider
    end
    local envKey = "GCPKG_PROVIDER_" .. tostring(category):upper():gsub("[^%w]", "_")
    local ev = gcpkg and gcpkg.sys and gcpkg.sys.getenv and gcpkg.sys.getenv(envKey)
    if type(ev) == "string" and ev ~= "" then return ev end
    if M._inPref or M._activating then return nil end
    local okPaths, pathsMod = pcall(require, "gcpkg.paths")
    if not (okPaths and pathsMod and pathsMod.configured) then return nil end
    M._inPref = true
    local pref = nil
    local okCfg, cfgMod = pcall(require, "gcpkg.config")
    if okCfg and cfgMod and type(cfgMod.read) == "function" then
        local okR, doc = pcall(cfgMod.read)
        if okR and type(doc) == "table" and type(doc.providers) == "table" then
            local p = doc.providers[category]
            if type(p) == "string" and p ~= "" then pref = p end
        end
    end
    M._inPref = false
    return pref
end

function M.service(category, name)
    M.ensure_activated()
    local cat = M._services[category]
    if not cat then return nil end
    local entry = cat[name]
    return entry and entry.impl or nil
end

function M.service_entries(category, opts)
    M.ensure_activated()
    opts = opts or {}
    local cat = M._services[category]
    if not cat then return {} end
    local pref = configured_preference(category, opts)
    local list = {}
    for name, entry in pairs(cat) do
        local prio = entry.priority or 50
        if type(entry.impl) == "table" and type(entry.impl.effective_priority) == "function" then
            local okP, ep = pcall(entry.impl.effective_priority, opts)
            if okP and tonumber(ep) then prio = tonumber(ep) end
        end
        if pref and name == pref then prio = prio + 10000 end
        list[#list + 1] = { entry = entry, prio = prio }
    end
    table.sort(list, function(a, b)
        if a.prio ~= b.prio then return a.prio > b.prio end
        return tostring(a.entry.name) < tostring(b.entry.name)
    end)
    local out = {}
    for i, item in ipairs(list) do out[i] = item.entry end
    return out
end

function M.services(category, opts)
    local out = {}
    for i, e in ipairs(M.service_entries(category, opts)) do
        out[i] = e.impl
    end
    return out
end

function M.select_service(category, opts, predicate)
    opts = opts or {}
    for _, impl in ipairs(M.services(category, opts)) do
        local avail = true
        if type(impl) == "table" and type(impl.available) == "function" then
            local okA, res = pcall(impl.available, opts)
            avail = okA and res == true
        end
        if avail then
            if not predicate or predicate(impl) then
                return impl
            end
        end
    end
    return nil
end

function M.services_with_method(methodName, opts)
    M.ensure_activated()
    local seen, out = {}, {}
    local cats = {}
    for c in pairs(M._services) do cats[#cats + 1] = c end
    table.sort(cats)
    for _, cat in ipairs(cats) do
        for _, impl in ipairs(M.services(cat, opts)) do
            if type(impl) == "table" and type(impl[methodName]) == "function" and not seen[impl] then
                seen[impl] = true
                out[#out + 1] = impl
            end
        end
    end
    return out
end

-- ------------------------------------------------------------------- Hooks ---

function M.register_hook(event, fn, priority, name)
    assert(type(event) == "string" and event ~= "", "bus.register_hook: event required")
    assert(type(fn) == "function", "bus.register_hook: function required")
    M._hooks[event] = M._hooks[event] or {}
    M._hookVersion = (M._hookVersion or 0) + 1
    local list = M._hooks[event]
    if name then
        for i, h in ipairs(list) do
            if h.name == name then
                list[i] = { fn = fn, priority = tonumber(priority) or 50, name = name }
                table.sort(list, function(a, b) return a.priority > b.priority end)
                return
            end
        end
    end
    list[#list + 1] = { fn = fn, priority = tonumber(priority) or 50, name = name }
    table.sort(list, function(a, b) return a.priority > b.priority end)
end

function M.emit(event, ...)
    M.ensure_activated()
    local list = M._hooks[event]
    if not list then return end
    for _, h in ipairs(list) do
        h.fn(...)
    end
end

function M.collect(event, ...)
    M.ensure_activated()
    local list = M._hooks[event]
    local out = {}
    if not list then return out end
    for _, h in ipairs(list) do
        local res = h.fn(...)
        if res ~= nil then out[#out + 1] = res end
    end
    return out
end

-- ---------------------------------------------------------------- Commands ---

function M.register_command(name, handler, meta)
    assert(type(name) == "string" and name ~= "", "bus.register_command: name required")
    assert(type(handler) == "function", "bus.register_command: handler function required")
    M._commands[name] = {
        name = name,
        handler = handler,
        meta = meta or {},
    }
end

function M.command(name)
    M.ensure_activated()
    return M._commands[name]
end

function M.commands()
    M.ensure_activated()
    local names = {}
    for k in pairs(M._commands) do names[#names + 1] = k end
    table.sort(names)
    local out = {}
    for i, k in ipairs(names) do out[i] = M._commands[k] end
    return out
end

-- --------------------------------------------------------- Lazy Module Bus ---

function M.register_module(modName, pathOrLoader, portDir)
    assert(type(modName) == "string" and modName ~= "", "bus.register_module: modName required")
    M._modules[modName] = { loader = pathOrLoader, dir = portDir }
end

function M.register_module_prefix(prefix, loaderFn)
    assert(type(prefix) == "string" and prefix ~= "", "bus.register_module_prefix: prefix required")
    assert(type(loaderFn) == "function", "bus.register_module_prefix: loaderFn required")
    M._prefixLoaders[prefix] = loaderFn
end

local function load_registered_module(name)
    local entry = M._modules[name]
    if entry then
        local mod
        if type(entry.loader) == "function" then
            mod = entry.loader(name, M)
        elseif type(entry.loader) == "string" then
            local prevDir = _G.GCPKG_PORT_DIR
            _G.GCPKG_PORT_DIR = entry.dir
            local ok, res = pcall(gcpkg.sys.loadchunk, entry.loader)
            _G.GCPKG_PORT_DIR = prevDir
            if not ok then error(res, 0) end
            mod = res
        end
        if mod == nil then mod = true end
        package.loaded[name] = mod
        return mod, true
    end
    for pfx, fn in pairs(M._prefixLoaders) do
        if name:sub(1, #pfx) == pfx then
            local mod = fn(name:sub(#pfx + 1), name)
            if mod ~= nil then
                package.loaded[name] = mod
                return mod, true
            end
        end
    end
    return nil, false
end

function M.install_loader()
    if M._installedRequire then return end
    M._installedRequire = true
    local origRequire = _G.require
    _G.require = function(name)
        if type(name) == "string" then
            if package.loaded[name] ~= nil then
                return package.loaded[name]
            end
            -- First try already-registered plugin modules.
            local mod, found = load_registered_module(name)
            if found then return mod end
            -- Try built-in microkernel module first (avoids re-entrancy during activation).
            local ok, res = pcall(origRequire, name)
            if ok then return res end
            -- Not a microkernel file: ensure plugin ports are activated and retry!
            if not M._activating then
                M.ensure_activated()
                local mod2, found2 = load_registered_module(name)
                if found2 then return mod2 end
            end
            error(res, 0)
        end
        return origRequire(name)
    end
end

-- --------------------------------------------------- Port Plugin Discovery ---

local function activate_plugin_file(portId, dir, pluginPath)
    if M._activatedDirs[dir] then return end
    M._activatedDirs[dir] = true
    local prevDir = _G.GCPKG_PORT_DIR
    _G.GCPKG_PORT_DIR = dir
    local ok, mod = pcall(gcpkg.sys.loadchunk, pluginPath)
    _G.GCPKG_PORT_DIR = prevDir
    if not ok then
        error("plugin port '" .. tostring(portId) .. "' failed to load (" .. pluginPath .. "): " .. tostring(mod), 0)
    end
    if type(mod) == "table" and type(mod.activate) == "function" then
        local prevDir2 = _G.GCPKG_PORT_DIR
        _G.GCPKG_PORT_DIR = dir
        local okA, errA = pcall(mod.activate, M, dir, portId)
        _G.GCPKG_PORT_DIR = prevDir2
        if not okA then
            error("plugin port '" .. tostring(portId) .. "' activate() failed: " .. tostring(errA), 0)
        end
    end
end

function M.activate_roots(roots)
    M.install_loader()
    local searchRoots = default_plugin_roots(roots)
    local toScan = {}
    for _, r in ipairs(searchRoots) do
        if not M._activatedRoots[r] and gcpkg and gcpkg.sys and gcpkg.sys.isdir(r) then
            M._activatedRoots[r] = true
            toScan[#toScan + 1] = r
        end
    end
    if #toScan == 0 then return end

    local prevAct = M._activating
    M._activating = true
    local ok, err = pcall(function()
        local entries = {}
        local deepRoots, shallowRoots = {}, {}
        for _, r in ipairs(toScan) do
            local leaf = r:match("([^/\\]+)[/\\]?$") or ""
            if leaf == "core-ports" then
                deepRoots[#deepRoots + 1] = r
            else
                shallowRoots[#shallowRoots + 1] = r
            end
        end
        if #deepRoots > 0 then
            if gcpkg.sys.scan_ports then
                local scanned = gcpkg.sys.scan_ports(deepRoots)
                for _, item in ipairs(scanned or {}) do
                    if item.has_plugin then
                        entries[#entries + 1] = { id = item.id, dir = item.dir, file = raw_join(item.dir, "plugin.lua") }
                    end
                end
            else
                local function walk(d, rel)
                    if rel ~= "" and gcpkg.sys.isfile(raw_join(d, "plugin.lua")) then
                        entries[#entries + 1] = { id = rel, dir = d, file = raw_join(d, "plugin.lua") }
                    end
                    for _, name in ipairs(gcpkg.sys.listdir(d) or {}) do
                        if name:sub(1, 1) ~= "." and name:sub(1, 1) ~= "_" then
                            local child = raw_join(d, name)
                            if gcpkg.sys.isdir(child) then
                                walk(child, rel ~= "" and (rel .. "/" .. name) or name)
                            end
                        end
                    end
                end
                for _, r in ipairs(deepRoots) do walk(r, "") end
            end
        end
        -- For large application port trees (`ports/`), probe only top-level `<pkg>/plugin.lua`
        -- (plus `plugins/*/plugin.lua` if present) to keep CLI startup O(top-level) and sub-100ms!
        for _, r in ipairs(shallowRoots) do
            for _, name in ipairs(gcpkg.sys.listdir(r) or {}) do
                if name:sub(1, 1) ~= "." and name:sub(1, 1) ~= "_" then
                    local child = raw_join(r, name)
                    local pf = raw_join(child, "plugin.lua")
                    if gcpkg.sys.isfile(pf) then
                        entries[#entries + 1] = { id = name, dir = child, file = pf }
                    elseif name == "plugins" and gcpkg.sys.isdir(child) then
                        for _, sub in ipairs(gcpkg.sys.listdir(child) or {}) do
                            local subDir = raw_join(child, sub)
                            local subPf = raw_join(subDir, "plugin.lua")
                            if gcpkg.sys.isfile(subPf) then
                                entries[#entries + 1] = { id = "plugins/" .. sub, dir = subDir, file = subPf }
                            end
                        end
                    end
                end
            end
        end
        -- Activate `platforms/*` first so path/OS services are available to all other plugins.
        table.sort(entries, function(a, b)
            local ap = a.id:sub(1, 10) == "platforms/" and 0 or (a.id:sub(1, 8) == "plugins/" and 1 or 2)
            local bp = b.id:sub(1, 10) == "platforms/" and 0 or (b.id:sub(1, 8) == "plugins/" and 1 or 2)
            if ap ~= bp then return ap < bp end
            return a.id < b.id
        end)
        for _, e in ipairs(entries) do
            M._discoveredPlugins[#M._discoveredPlugins + 1] = e
            activate_plugin_file(e.id, e.dir, e.file)
        end
    end)
    M._activating = prevAct
    if not ok then error(err, 0) end
end

function M.discovered_plugins()
    M.ensure_activated()
    return M._discoveredPlugins
end

-- Fast-path activation for isolated worker VMs: skips redundant directory scans
-- by activating the exact plugin list already discovered by the coordinator VM.
function M.activate_list(entries)
    M.install_loader()
    local prevAct = M._activating
    M._activating = true
    local ok, err = pcall(function()
        for _, e in ipairs(entries or {}) do
            M._discoveredPlugins[#M._discoveredPlugins + 1] = e
            activate_plugin_file(e.id, e.dir, e.file)
        end
    end)
    M._activating = prevAct
    M._defaultActivated = true
    if not ok then error(err, 0) end
end

function M.ensure_activated(roots)
    if M._activating then return end
    if not roots and M._defaultActivated then return end
    M.activate_roots(roots)
    if not roots then M._defaultActivated = true end
end

function M.reset()
    M._services = {}
    M._hooks = {}
    M._commands = {}
    M._modules = {}
    M._prefixLoaders = {}
    M._activatedDirs = {}
    M._activatedRoots = {}
    M._discoveredPlugins = {}
    M._defaultActivated = false
    M._hookVersion = (M._hookVersion or 0) + 1
end

return M
