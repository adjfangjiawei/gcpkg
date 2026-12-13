-- gcpkg.channels -- pure microkernel install-channel plugin loader.
--
-- Contains ZERO hardcoded install-channel lists or package-manager names.
-- Every install channel is a versioned plugin port discovered from
-- `<ports-root>/channels/*/features.yaml`.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = { _reg_cache = {}, _mod_cache = {}, _loaded_cache = {} }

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

-- Discover install-channel plugin ports directly from `<root>/channels/*/features.yaml`
-- (first root wins; ZERO static `install-channels.yaml` lookup table!).
function M.registry(roots)
    local eff = effective_roots(roots)
    local key = table.concat(eff, "\0")
    if M._reg_cache[key] then
        return M._reg_cache[key], eff
    end
    local reg = {}
    for _, root in ipairs(eff) do
        local chDir = util.join(root, "channels")
        if fs.isdir(chDir) then
            local entries = fs.listdir(chDir) or {}
            table.sort(entries)
            for _, dirName in ipairs(entries) do
                if dirName:sub(1, 1) ~= "." and dirName:sub(1, 1) ~= "_" then
                    local fpath = util.join(chDir, dirName, "features.yaml")
                    if fs.isfile(fpath) then
                        local ok, doc = pcall(yaml.parse_file, fpath)
                        if ok and type(doc) == "table" and type(doc.channel) == "table" then
                            local v = doc.channel
                            local k = tostring(v.name or dirName)
                            if not reg[k] then
                                reg[k] = {
                                    name = k,
                                    port = tostring(doc.port or ("channels/" .. dirName)),
                                    kind = tostring(v.kind or "foreign"),
                                    role = v.role and tostring(v.role) or nil,
                                    aliases = type(v.aliases) == "table" and v.aliases or {},
                                    markers = type(v.markers) == "table" and v.markers or {},
                                    platforms = type(v.platforms) == "table" and v.platforms or {},
                                    priority = tonumber(v.priority) or 100,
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
    local _, eff = M.registry(roots)
    local key = table.concat(eff, "\0")
    if M._loaded_cache[key] then
        return M._loaded_cache[key]
    end
    local out = {}
    for _, entry in ipairs(M.ordered_channels(roots)) do
        local ok, mod = pcall(M.load, entry.name, { direct = true, roots = roots })
        if ok and type(mod) == "table" then
            out[#out + 1] = { entry = entry, mod = mod }
        end
    end
    M._loaded_cache[key] = out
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
        error("gcpkg: unknown install channel '" .. k .. "' (not declared in channels/*/features.yaml)")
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

    local function load_ch_chunk(path, chDir)
        local prevDir = _G.GCPKG_CHANNEL_DIR
        _G.GCPKG_CHANNEL_DIR = chDir
        local ok, mod = pcall(gcpkg.sys.loadchunk, path)
        _G.GCPKG_CHANNEL_DIR = prevDir
        if not ok then error(mod) end
        return mod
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
            local chDir = util.join(manifest.prefix, "share", "gcpkg-channels")
            local p = util.join(chDir, k .. ".lua")
            assert(fs.isfile(p), "gcpkg: channel script '" .. k .. ".lua' missing in " .. entry.port .. " (" .. p .. ")")
            local mod = load_ch_chunk(p, chDir)
            M._mod_cache[cacheKey] = mod
            return mod
        end
    end

    -- 2. Direct read-only load from port directory (used by `gcpkg backends` probe and storeless tests).
    local dir = portMod.find(entry.port, effRoots)
    if dir then
        local p = util.join(dir, "channel.lua")
        if fs.isfile(p) then
            local mod = load_ch_chunk(p, dir)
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

--- Load sibling `features.yaml`'s `channel:` metadata for the currently-loading channel plugin.
function M.channel_meta(dir)
    dir = dir or _G.GCPKG_CHANNEL_DIR or _G.GCPKG_PORT_DIR
    if not dir then return {} end
    local fp = util.join(dir, "features.yaml")
    if not fs.isfile(fp) then return {} end
    local ok, doc = pcall(yaml.parse_file, fp)
    if ok and type(doc) == "table" and type(doc.channel) == "table" then
        return doc.channel
    end
    return {}
end

--- Data-driven OS package-manager channel factory.
--- Every OS channel port declares all static data (`bin`, `platforms`, `install_cmd`,
--- `update_cmd`, `prefix_*`, `default_prefix`, `env`, `lib_subdirs`, `bin_only`) in
--- its own `features.yaml` (`channel:`), keeping its `channel.lua` purely behavioral.
function M.make_os_channel(spec)
    local meta = spec or M.channel_meta()
    local execMod = require("gcpkg.exec")
    local name = tostring(meta.name or "os-channel")
    local bin = tostring(meta.bin or name)
    local plats = type(meta.platforms) == "table" and meta.platforms or {}
    local platLabel = tostring(meta.platform_label or table.concat(plats, "/"))
    local ch = { name = name, kind = tostring(meta.kind or "os"), platform = platLabel, bin = bin }

    local function validate_pkg(pkg)
        if type(pkg) ~= "string" or pkg == "" or pkg:match("^%-") or pkg:match("[%c%s]") then
            error("gcpkg channel '" .. name .. "': invalid package name: " .. tostring(pkg))
        end
        return pkg
    end

    local function host_matches(hostOs)
        if #plats == 0 then return true end
        local h = tostring(hostOs or ""):lower()
        if h == "darwin" then h = "macos" end
        for _, p in ipairs(plats) do
            local pl = tostring(p):lower()
            if pl == h or (pl == "macos" and tostring(hostOs):lower() == "darwin") or
               (pl == "unix" and h ~= "windows") then
                return true
            end
        end
        return false
    end

    function ch.probe()
        local hostOs = gcpkg.sys.os()
        if not host_matches(hostOs) then
            return false, name .. " requires " .. platLabel .. " (host: " .. tostring(hostOs) .. ")"
        end
        if execMod.have(bin) then
            return true, bin .. " (" .. platLabel .. ")"
        end
        return false, bin .. " not found"
    end

    function ch.prefix()
        if type(meta.prefix_cmd) == "table" and #meta.prefix_cmd > 0 then
            local ok, out, code = pcall(execMod.capture, meta.prefix_cmd, { toolchain = false })
            if ok and code == 0 and type(out) == "string" then
                local p = util.trim(out)
                if p ~= "" and fs.isdir(p) then return p end
            end
        end
        if type(meta.prefix_env_list) == "string" and meta.prefix_env_list ~= "" then
            local raw = gcpkg.sys.getenv(meta.prefix_env_list)
            if type(raw) == "string" and raw ~= "" then
                local chosen = nil
                for tok in raw:gmatch("%S+") do
                    if fs.isdir(tok) then chosen = tok end
                end
                if chosen then return chosen end
            end
        end
        for _, k in ipairs(meta.prefix_env or {}) do
            local v = gcpkg.sys.getenv(k)
            if type(v) == "string" and v ~= "" then return v:gsub("\\", "/") end
        end
        if type(meta.prefix_env_sub) == "table" and meta.prefix_env_sub.var then
            local v = gcpkg.sys.getenv(meta.prefix_env_sub.var)
            if type(v) == "string" and v ~= "" then
                return util.join(v:gsub("\\", "/"), meta.prefix_env_sub.subdir or "")
            end
        end
        for _, cand in ipairs(meta.prefix_candidates or {}) do
            if fs.isdir(cand) then return cand end
        end
        return tostring(meta.default_prefix or "/usr")
    end

    function ch.install_cmd(pkg)
        pkg = validate_pkg(pkg)
        local cmd = {}
        for _, tok in ipairs(meta.install_cmd or { bin, "install", "{pkg}" }) do
            cmd[#cmd + 1] = (tok == "{pkg}") and pkg or tostring(tok)
        end
        return cmd
    end

    if type(meta.update_cmd) == "table" and #meta.update_cmd > 0 then
        function ch.update_cmd()
            return util.deepcopy(meta.update_cmd)
        end
    end

    local function layout(pfx)
        local binaries = fs.isdir(util.join(pfx, "bin")) and { util.join(pfx, "bin") } or {}
        if meta.bin_only then return {}, {}, binaries end
        local includes = fs.isdir(util.join(pfx, "include")) and { util.join(pfx, "include") } or {}
        local libdirs = {}
        for _, sub in ipairs(meta.lib_subdirs or { "lib" }) do
            local d = util.join(pfx, sub)
            if fs.isdir(d) then libdirs[#libdirs + 1] = d end
        end
        return includes, libdirs, binaries
    end

    function ch.install(pkg, opts)
        opts = opts or {}
        pkg = validate_pkg(pkg)
        local ok, detail = ch.probe()
        if not ok then
            error("gcpkg channel '" .. name .. "' unavailable on this host (" .. tostring(detail) .. ")")
        end
        local execFn = opts.exec or execMod.run
        local env = util.merge(meta.env or {}, opts.env or {})
        if opts.update and type(ch.update_cmd) == "function" then
            execFn(ch.update_cmd(), { log = opts.log, env = env, toolchain = false })
        end
        if not opts.skip_install then
            execFn(ch.install_cmd(pkg), { log = opts.log, env = env, toolchain = false })
        end
        local pfx = ch.prefix()
        local includes, libdirs, binaries = layout(pfx)
        return {
            scope = "system",
            system_effects = { name .. ":" .. pkg },
            manager = name,
            package = pkg,
            prefix = pfx,
            includes = includes,
            libdirs = libdirs,
            binaries = binaries,
        }
    end

    function ch.resolve(pkg, cfg)
        pkg = validate_pkg(pkg)
        local res = ch.install(pkg, {
            log = cfg and cfg.log,
            env = cfg and cfg.env,
            exec = cfg and cfg.exec,
            update = cfg and cfg.update,
            skip_install = cfg and cfg.dry_run,
        })
        local pfx = res.prefix or ch.prefix()
        return {
            schema = 1,
            external = true,
            name = name .. ":" .. pkg,
            key = name .. "-" .. pkg:gsub("[^%w%._%-]", "_"),
            version = "system",
            prefix = pfx,
            scope = "system",
            system_effects = res.system_effects,
            relocation = { strategy = "reinstall", needs_patchelf = false, needs_prefix_rewrite = false, elf_count = 0 },
            includes = res.includes or {},
            libdirs = res.libdirs or {},
            binaries = res.binaries or {},
            libs = {}, defines = {}, link_flags = {}, deps = {}, features = {}, provides = {},
        }
    end

    return ch
end

return M
