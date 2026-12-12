-- gcpkg.build_rules -- pure microkernel build-system plugin loader.
--
-- The microkernel contains ZERO hardcoded build systems. Every build system
-- lives as a versioned port declared in `<ports-root>/systems/build-systems.yaml`;
-- entries marked `bootstrap: true` serve as cold-start roots so a fresh store
-- can bootstrap with zero circular dependencies.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = { _reg_cache = {}, _mod_cache = {} }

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

-- Load merged `build-systems.yaml` across port roots (first root wins so a
-- project's `gcpkg-ports/systems/build-systems.yaml` or `gcpkg-ports/build-systems.yaml`
-- can override or add build systems).
function M.registry(roots)
    local eff = effective_roots(roots)
    local key = table.concat(eff, "\0")
    if M._reg_cache[key] then
        return M._reg_cache[key], eff
    end
    local reg = {}
    for _, root in ipairs(eff) do
        local candidates = {
            util.join(root, "systems", "build-systems.yaml"),
            util.join(root, "build-systems.yaml"),
        }
        for _, p in ipairs(candidates) do
            if fs.isfile(p) then
                local ok, doc = pcall(yaml.parse_file, p)
                if ok and type(doc) == "table" then
                    local tbl = type(doc.build_systems) == "table" and doc.build_systems or doc
                    for k, v in pairs(tbl) do
                        if k ~= "schema" and not reg[k] then
                            if type(v) == "table" and v.port then
                                reg[k] = {
                                    name = tostring(k),
                                    port = tostring(v.port),
                                    rule = tostring(v.rule or k),
                                    bootstrap = v.bootstrap == true,
                                    priority = tonumber(v.priority) or 100,
                                    aliases = type(v.aliases) == "table" and v.aliases or {},
                                    markers = type(v.markers) == "table" and v.markers or {},
                                }
                            elseif type(v) == "string" then
                                reg[k] = {
                                    name = tostring(k),
                                    port = v,
                                    rule = k,
                                    bootstrap = false,
                                    priority = 100,
                                    markers = {},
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

function M.ordered_plugins(roots)
    local reg = M.registry(roots)
    local list = {}
    for _, entry in pairs(reg) do
        list[#list + 1] = entry
    end
    table.sort(list, function(a, b)
        if a.priority ~= b.priority then return a.priority < b.priority end
        return a.name < b.name
    end)
    return list
end

function M.loaded_plugins(roots)
    local out = {}
    for _, entry in ipairs(M.ordered_plugins(roots)) do
        local ok, mod = pcall(M.load, entry.name, { direct = true, roots = roots })
        if ok and type(mod) == "table" then
            out[#out + 1] = { entry = entry, mod = mod }
        end
    end
    return out
end

function M.is_builtin(kind, roots)
    local entry = M.spec_for(kind, roots)
    return entry ~= nil and entry.bootstrap == true
end

function M.resolve_alias(kind, roots)
    local k = tostring(kind or ""):lower()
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

function M.resolve_helper(helperName, roots)
    for _, entry in ipairs(M.ordered_plugins(roots)) do
        local ok, mod = pcall(M.load, entry.name, { direct = true, roots = roots })
        if ok and type(mod) == "table" and type(mod.helpers) == "table" and type(mod.helpers[helperName]) == "function" then
            return mod.helpers[helperName]
        end
    end
    return nil
end

function M.spec_for(kind, roots)
    local canon = M.resolve_alias(kind, roots)
    local reg = M.registry(roots)
    return reg[canon]
end

-- Load a build-system adapter module by kind from its port declared in `build-systems.yaml`.
function M.load(kind, opts)
    opts = opts or {}
    local roots = opts.roots or (opts.cfg and opts.cfg.ports)
    local k = M.resolve_alias(kind, roots)
    local reg, effRoots = M.registry(roots)
    local entry = (opts.port and { port = opts.port, rule = opts.rule or k, bootstrap = false }) or reg[k]
    if not entry then
        error("gcpkg: unknown build system '" .. k .. "' (not declared in build-systems.yaml)")
    end

    local portMod = require("gcpkg.port")
    local st = opts.store or (opts.cfg and opts.cfg.store) or (opts.ctx and opts.ctx.store)

    -- Strict explicit-dependency enforcement for non-bootstrap build systems:
    -- Cold-start bootstrap roots (`bootstrap: true`, defaulting to `system`)
    -- may be loaded directly; higher-level build systems MUST be explicitly
    -- declared in features.yaml / build.lua dependencies.
    if not entry.bootstrap and opts.ctx and opts.ctx.port_dir then
        local declared = (type(opts.ctx.dep) == "function" and opts.ctx.dep(entry.port))
        if not declared then
            error(string.format(
                "E_UNDECLARED_BUILD_TOOL: port '%s' attempted to use build system '%s' without explicitly declaring '%s' in features.yaml (e.g. `requires: [\"%s\"]`) or build.lua `dependencies`",
                tostring(opts.ctx.name or opts.ctx.port_dir), k, entry.port, entry.port
            ), 0)
        end
    end

    local function load_rule_chunk(path, ruleDir)
        local prevDir = _G.GCPKG_RULE_DIR
        _G.GCPKG_RULE_DIR = ruleDir
        local ok, mod = pcall(gcpkg.sys.loadchunk, path)
        _G.GCPKG_RULE_DIR = prevDir
        if not ok then error(mod) end
        return mod
    end

    local rootsKey = table.concat(effRoots, "\0")
    local cacheKey = entry.port .. "|" .. entry.rule .. "|" .. ((opts.direct or not st) and "direct" or st.root) .. "|" .. rootsKey
    if M._mod_cache[cacheKey] then
        return M._mod_cache[cacheKey]
    end

    -- 1. If the caller already depends on the rule port in ctx, load straight from ctx.load_rule.
    if opts.direct ~= true and opts.ctx and type(opts.ctx.dep) == "function" and opts.ctx.dep(entry.port) then
        local mod = opts.ctx.load_rule(entry.port, entry.rule)
        M._mod_cache[cacheKey] = mod
        return mod
    end

    -- 2. For bootstrap roots (or direct/storeless static loading), load directly
    -- from the port's `rules.lua` to avoid circular cold-start installs.
    if entry.bootstrap or opts.direct == true or not st then
        local dir = portMod.find(entry.port, effRoots)
        if dir then
            local p = util.join(dir, "rules.lua")
            if fs.isfile(p) then
                local mod = load_rule_chunk(p, dir)
                M._mod_cache[cacheKey] = mod
                return mod
            end
        end
    end

    -- 3. Install/reuse the versioned build-rule tool port in the store and load
    -- its installed share/gcpkg-rules/<rule>.lua.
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
            local rulesDir = util.join(manifest.prefix, "share", "gcpkg-rules")
            local p = util.join(rulesDir, entry.rule .. ".lua")
            assert(fs.isfile(p), "gcpkg: build-rule '" .. entry.rule .. ".lua' missing in " .. entry.port .. " (" .. p .. ")")
            local mod = load_rule_chunk(p, rulesDir)
            M._mod_cache[cacheKey] = mod
            return mod
        end
    end

    error("gcpkg: build-system rule port '" .. entry.port .. "' not found in port roots:\n  " ..
          table.concat(effRoots, "\n  "))
end

-- Generic build-system auto-dispatcher (formerly `lua/gcpkg/build/auto.lua`).
-- Zero hardcoded build systems: delegates strictly to `detect.build_system` +
-- `build_rules.load(kind)` + generic header-only fallback.
local function has_headers(src)
    if fs.isdir(util.join(src, "include")) then return true end
    for _, entry in ipairs(fs.listdir(src) or {}) do
        if entry:match("%.h$") or entry:match("%.hpp$") or entry:match("%.hh$") or entry:match("%.hxx$") then
            return true
        end
    end
    return false
end

function M.auto_available(src, roots)
    local detect = require("gcpkg.detect")
    local kind = detect.build_system(src, roots)
    if kind and M.spec_for(kind, roots) then
        return kind, kind
    end
    if has_headers(src) then
        return "header", nil
    end
    return kind, nil
end

function M.auto_all(o)
    local kind, ruleKind = M.auto_available(o.src, o.roots)
    if kind == "header" then
        local incdir = util.join(o.prefix, "include")
        local libdir = util.join(o.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        local function copyTree(srcPath, dstPath)
            if fs.isdir(srcPath) then
                fs.mkdirs(dstPath)
                for _, child in ipairs(fs.listdir(srcPath) or {}) do
                    copyTree(util.join(srcPath, child), util.join(dstPath, child))
                end
            elseif fs.isfile(srcPath) then
                fs.copy(srcPath, dstPath)
            end
        end
        local srcInc = util.join(o.src, "include")
        if fs.isdir(srcInc) then
            for _, entry in ipairs(fs.listdir(srcInc) or {}) do
                copyTree(util.join(srcInc, entry), util.join(incdir, entry))
            end
        else
            for _, entry in ipairs(fs.listdir(o.src) or {}) do
                if entry:match("%.h$") or entry:match("%.hpp$") or entry:match("%.hh$") or entry:match("%.hxx$") then
                    fs.copy(util.join(o.src, entry), util.join(incdir, entry))
                end
            end
        end
        return { compdb_files = {} }
    end
    if not ruleKind then
        error("no automatic adapter for '" .. tostring(kind) ..
              "' in " .. tostring(o.src) ..
              "; specify `kind:` in gcpkg.yaml or write build.lua explicitly")
    end
    local impl = M.load(ruleKind, { store = o.store, roots = o.roots, ctx = o.ctx })
    return impl.all(o)
end

local autoFacade = {
    available = M.auto_available,
    all = M.auto_all,
}

function M.auto()
    return autoFacade
end

-- Install dynamic `require("gcpkg.build.<sys>")` plugin resolver so the
-- microkernel needs ZERO files under `lua/gcpkg/build/`.
function M.install_loader()
    if M._loader_installed then return end
    M._loader_installed = true
    local rawRequire = _G.require
    _G.require = function(name)
        if type(name) == "string" then
            local sysName = name:match("^gcpkg%.build%.(.+)$")
            if sysName then
                if sysName == "auto" then return autoFacade end
                return M.load(sysName)
            end
        end
        return rawRequire(name)
    end
end

return M
