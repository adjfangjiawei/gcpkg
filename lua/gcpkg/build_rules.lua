-- gcpkg.build_rules -- pure microkernel build-system plugin loader.
--
-- The microkernel contains ZERO hardcoded build systems (not even cc/make/
-- autotools/external). Every build system lives as a versioned port declared
-- in `<ports-root>/build-systems.yaml`; entries marked `bootstrap: true`
-- serve as cold-start roots (defaulting to `system` toolchain mode) so a fresh
-- store can bootstrap with zero circular dependencies.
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
    list[#list + 1] = gcpkg.sys.share() .. "/ports"
    list[#list + 1] = fs.cwd() .. "/ports"
    return util.uniq(list)
end

-- Load merged `build-systems.yaml` across port roots (first root wins so a
-- project's `gcpkg-ports/build-systems.yaml` can override or add build systems).
function M.registry(roots)
    local eff = effective_roots(roots)
    local key = table.concat(eff, "\0")
    if M._reg_cache[key] then
        return M._reg_cache[key], eff
    end
    local reg = {}
    for _, root in ipairs(eff) do
        local p = util.join(root, "build-systems.yaml")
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

function M.is_builtin(kind, roots)
    local entry = M.spec_for(kind, roots)
    return entry ~= nil and entry.bootstrap == true
end

function M.spec_for(kind, roots)
    local k = tostring(kind or "")
    local reg = M.registry(roots)
    return reg[k]
end

-- Load a build-system adapter module by kind from its port declared in `build-systems.yaml`.
function M.load(kind, opts)
    opts = opts or {}
    local k = tostring(kind or "")
    local reg, effRoots = M.registry(opts.roots or (opts.cfg and opts.cfg.ports))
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
                "E_UNDECLARED_BUILD_TOOL: port '%s' attempted to use build system '%s' without explicitly declaring '%s' in features.yaml (e.g. `requires: [\"suites/%s\"]` or `requires: [\"%s\"]`) or build.lua `dependencies`",
                tostring(opts.ctx.name or opts.ctx.port_dir), k, entry.port, k, entry.port
            ), 0)
        end
    end

    local cacheKey = entry.port .. "|" .. entry.rule .. "|" .. (st and st.root or "direct")
    if M._mod_cache[cacheKey] then
        return M._mod_cache[cacheKey]
    end

    -- 1. If the caller already depends on the rule port in ctx, load straight from ctx.load_rule.
    if opts.ctx and type(opts.ctx.dep) == "function" and opts.ctx.dep(entry.port) then
        local mod = opts.ctx.load_rule(entry.port, entry.rule)
        M._mod_cache[cacheKey] = mod
        return mod
    end

    -- 2. For bootstrap roots (or storeless static loading), load directly from
    -- the port's `rules.lua` to avoid circular cold-start installs.
    if entry.bootstrap or not st then
        local dir = portMod.find(entry.port, effRoots)
        if dir then
            local p = util.join(dir, "rules.lua")
            if fs.isfile(p) then
                local mod = gcpkg.sys.loadchunk(p)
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
                options = {},
                in_progress = {},
            })
            local p = util.join(manifest.prefix, "share", "gcpkg-rules", entry.rule .. ".lua")
            assert(fs.isfile(p), "gcpkg: build-rule '" .. entry.rule .. ".lua' missing in " .. entry.port .. " (" .. p .. ")")
            local mod = gcpkg.sys.loadchunk(p)
            M._mod_cache[cacheKey] = mod
            return mod
        end
    end

    error("gcpkg: build-system rule port '" .. entry.port .. "' not found in port roots:\n  " ..
          table.concat(effRoots, "\n  "))
end

return M
