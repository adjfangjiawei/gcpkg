-- gcpkg.channels -- pure microkernel install-channel plugin loader.
--
-- Contains ZERO hardcoded install-channel lists or package-manager names.
-- Every install channel is a versioned plugin port declared in
-- `<ports-root>/channels/install-channels.yaml`.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = { _reg_cache = {}, _mod_cache = {} }

--- Detect active host platform id via `gcpkg.platform` plugin registry.
function M.detect_platform(roots)
    return require("gcpkg.platform").id(roots)
end

local function effective_roots(roots)
    local port = require("gcpkg.port")
    local list = {}
    for _, r in ipairs(roots or port.get_roots() or {}) do
        list[#list + 1] = r
    end
    list[#list + 1] = gcpkg.sys.share() .. "/core-ports"
    list[#list + 1] = gcpkg.sys.share() .. "/ports"
    list[#list + 1] = fs.cwd() .. "/core-ports"
    list[#list + 1] = fs.cwd() .. "/ports"
    return port.expand_roots(list)
end

local function supports_platform(entry, plat)
    if not plat then return true end
    local plats = entry.platforms
    if type(plats) ~= "table" or #plats == 0 then return true end
    for _, p in ipairs(plats) do
        if tostring(p) == plat then return true end
    end
    return false
end

--- Load merged `install-channels.yaml` across port roots (first root wins).
function M.registry(roots)
    local eff = effective_roots(roots)
    local key = table.concat(eff, "\0")
    if M._reg_cache[key] then
        return M._reg_cache[key], eff
    end
    local reg = {}
    for _, root in ipairs(eff) do
        local candidates = {
            util.join(root, "channels", "install-channels.yaml"),
            util.join(root, "install-channels.yaml"),
        }
        for _, p in ipairs(candidates) do
            if fs.isfile(p) then
                local ok, doc = pcall(yaml.parse_file, p)
                if ok and type(doc) == "table" then
                    local tbl = type(doc.channels) == "table" and doc.channels or doc
                    for k, v in pairs(tbl) do
                        if k ~= "schema" and not reg[k] then
                            if type(v) == "table" and v.port then
                                reg[k] = {
                                    name = tostring(k),
                                    port = tostring(v.port),
                                    kind = tostring(v.kind or "foreign"),
                                    role = v.role and tostring(v.role) or nil,
                                    aliases = type(v.aliases) == "table" and v.aliases or {},
                                    markers = type(v.markers) == "table" and v.markers or {},
                                    platforms = type(v.platforms) == "table" and v.platforms or {},
                                    priority = tonumber(v.priority) or 100,
                                }
                            elseif type(v) == "string" then
                                reg[k] = {
                                    name = tostring(k),
                                    port = v,
                                    kind = "foreign",
                                    platforms = {},
                                    priority = 100,
                                }
                            end
                        end
                    end
                end
            end
        end
    end
    M._reg_cache[key] = reg
    return reg, eff
end

--- Return registered channels sorted by (priority, name), optionally filtered
--- by `{ kind = "os"|"foreign", platform = "linux"|... }`.
function M.ordered_channels(roots, filter)
    filter = filter or {}
    local reg = M.registry(roots)
    local list = {}
    for _, entry in pairs(reg) do
        if (not filter.kind or entry.kind == filter.kind)
           and supports_platform(entry, filter.platform) then
            list[#list + 1] = entry
        end
    end
    table.sort(list, function(a, b)
        if a.priority ~= b.priority then return a.priority < b.priority end
        return a.name < b.name
    end)
    return list
end

function M.resolve_alias(name, roots)
    local k = tostring(name or ""):lower()
    if k == "" then return k end
    local reg = M.registry(roots)
    if reg[k] then return k end
    for canon, entry in pairs(reg) do
        for _, a in ipairs(entry.aliases or {}) do
            if tostring(a):lower() == k then return canon end
        end
    end
    return k
end

function M.ordered_plugins(roots)
    return M.ordered_channels(roots)
end

function M.loaded_plugins(roots)
    local out = {}
    for _, entry in ipairs(M.ordered_channels(roots)) do
        local ok, mod = pcall(M.load, entry.name, { direct = true, roots = roots })
        if ok and type(mod) == "table" then
            out[#out + 1] = { entry = entry, mod = mod }
        end
    end
    return out
end

function M.resolve_helper(helperName, roots)
    for _, entry in ipairs(M.ordered_channels(roots)) do
        local ok, mod = pcall(M.load, entry.name, { direct = true, roots = roots })
        if ok and type(mod) == "table" and type(mod.helpers) == "table" and type(mod.helpers[helperName]) == "function" then
            return mod.helpers[helperName]
        end
    end
    return nil
end

function M.spec_for(name, roots)
    local reg = M.registry(roots)
    local canon = M.resolve_alias(name, roots)
    return reg[canon]
end

--- Load a channel plugin module from its versioned channel port.
--- When `opts.store` is provided and `opts.direct ~= true`, installs/reuses the
--- channel port inside `$GCPKG_STORE` and loads `<prefix>/share/gcpkg-channels/<name>.lua`.
--- For read-only probing (`gcpkg backends`), pass `direct = true` to avoid side effects.
function M.load(name, opts)
    opts = opts or {}
    local roots = opts.roots or (opts.cfg and opts.cfg.ports)
    local k = M.resolve_alias(name, roots)
    local reg, effRoots = M.registry(roots)
    local entry = (opts.port and { name = k, port = opts.port }) or reg[k]
    if not entry then
        error("gcpkg: unknown install channel '" .. k .. "' (not declared in install-channels.yaml)")
    end

    local portMod = require("gcpkg.port")
    local st = (opts.direct ~= true) and (opts.store or (opts.cfg and opts.cfg.store) or (opts.ctx and opts.ctx.store)) or nil

    -- Strict explicit-dependency enforcement for ports:
    -- A port invoking an install channel must explicitly declare `channels/<name>`
    -- (or `channels/system` when auto-dispatching via the `system` feature).
    local activeCtx = opts.ctx or (opts.cfg and opts.cfg.ctx)
    if opts.direct ~= true and activeCtx and activeCtx.port_dir then
        local allowSystem = (entry.kind == "os") and activeCtx.dep("channels/system")
        local declared = type(activeCtx.dep) == "function"
            and (activeCtx.dep(entry.port) or allowSystem)
        if not declared then
            error(string.format(
                "E_UNDECLARED_CHANNEL: port '%s' attempted to use install channel '%s' without explicitly declaring '%s' in features.yaml `requires:` or build.lua `dependencies`",
                tostring(activeCtx.name or activeCtx.port_dir), k, entry.port
            ), 0)
        end
    end

    local rootsKey = table.concat(effRoots, "\0")
    local cacheKey = entry.port .. "|" .. k .. "|" .. (st and st.root or "direct") .. "|" .. rootsKey
    if M._mod_cache[cacheKey] then
        return M._mod_cache[cacheKey]
    end

    -- 1. Store-installed versioned channel port (when executing an install/resolve with a store).
    if st then
        local dir = portMod.find(entry.port, effRoots)
        if dir then
            local manifest = portMod.install(entry.port, {
                store = st,
                ports = effRoots,
                requests = {},
                options = (opts.cfg and opts.cfg.options) or {},
                no_cache = opts.cfg and opts.cfg.no_cache,
                in_progress = (opts.cfg and opts.cfg.in_progress) or {},
                _resolved = opts.cfg and opts.cfg._resolved,
            })
            local p = util.join(manifest.prefix, "share", "gcpkg-channels", k .. ".lua")
            assert(fs.isfile(p), "gcpkg: channel script '" .. k .. ".lua' missing in " .. entry.port .. " (" .. p .. ")")
            local mod = gcpkg.sys.loadchunk(p)
            M._mod_cache[cacheKey] = mod
            return mod
        end
    end

    -- 2. Direct read-only load from port directory (used by `gcpkg backends` probe and storeless tests).
    local dir = portMod.find(entry.port, effRoots)
    if dir then
        local p = util.join(dir, "channel.lua")
        if fs.isfile(p) then
            local mod = gcpkg.sys.loadchunk(p)
            M._mod_cache[cacheKey] = mod
            return mod
        end
    end

    error("gcpkg: install-channel port '" .. entry.port .. "' not found in port roots:\n  " ..
          table.concat(effRoots, "\n  "))
end

function M.probe(name, opts)
    opts = util.merge(opts or {}, { direct = true })
    local okLoad, modOrErr = pcall(M.load, name, opts)
    if not okLoad then
        return false, tostring(modOrErr)
    end
    if type(modOrErr.probe) == "function" then
        local ok, a, b = pcall(modOrErr.probe)
        if ok then return a == true, b or "" end
        return false, tostring(a)
    end
    return true, "loaded"
end

--- Auto-detect the highest-priority available OS install channel on this host.
function M.detect_os_channel(roots)
    local plat = M.detect_platform()
    for _, entry in ipairs(M.ordered_channels(roots, { kind = "os", platform = plat })) do
        local ok = M.probe(entry.name, { roots = roots })
        if ok then return entry.name end
    end
    return nil
end

--- Dynamically check whether a port's enabled features table selects any
--- registered OS install channel (or `"system"` -> `"auto"`).
function M.selected_os_feature(enabledFeatures, roots)
    if type(enabledFeatures) ~= "table" then return nil end
    local reg = M.registry(roots)
    for _, feat in ipairs(util.keys(enabledFeatures)) do
        if enabledFeatures[feat] and reg[feat] and reg[feat].kind == "os" then
            return feat
        end
    end
    if enabledFeatures["system"] then
        return "auto"
    end
    return nil
end

--- Install a package via an OS install channel (`channelName` or `"auto"`).
--- `pkgSpec` may be a string or a table mapping channel names (or `default`) to package names.
function M.install_pkg(channelName, pkgSpec, opts)
    opts = opts or {}
    local roots = opts.roots
    local mgr = (not channelName or channelName == "auto") and M.detect_os_channel(roots) or tostring(channelName)
    if not mgr or not M.spec_for(mgr, roots) then
        error("gcpkg.channels: no supported OS install channel available (requested: " .. tostring(channelName) .. ")")
    end
    local mod = M.load(mgr, { store = opts.store, roots = roots, ctx = opts.ctx })
    local pkg = type(pkgSpec) == "table" and (pkgSpec[mgr] or pkgSpec.default) or tostring(pkgSpec)
    if not pkg or pkg == "" then
        error("gcpkg.channels: no package name defined for channel '" .. mgr .. "'")
    end
    assert(type(mod.install) == "function", "gcpkg.channels: channel '" .. mgr .. "' does not support install()")
    return mod.install(pkg, opts)
end

--- Resolve a `<channel>:<spec>` dependency via its versioned channel port.
function M.resolve(channelName, spec, cfg)
    local mod = M.load(channelName, {
        store = cfg and cfg.store,
        roots = cfg and cfg.ports,
        ctx = cfg and cfg.ctx,
        cfg = cfg,
    })
    assert(type(mod.resolve) == "function", "gcpkg.channels: channel '" .. tostring(channelName) .. "' does not implement resolve()")
    return mod.resolve(spec, cfg)
end

return M
