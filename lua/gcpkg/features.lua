-- Feature resolution.
--
-- Each library owns ONE features.yaml (declarative data) and ONE build.lua
-- (behaviour). A feature may inject configure args, environment variables,
-- defines, extra port requirements and "provides" tags. Lua build scripts read
-- the resolved aggregate (ctx.feature_args(), ctx.features), so YAML can tune a
-- build without touching the build script -- and without touching gcpkg itself.
local util = require("gcpkg.util")
local M = {}

-- Top-level metadata in features.yaml must never be mistaken for a feature.
-- `versions:` (per-release sources) and the project/workspace keys are maps,
-- so without this filter `describe()` would print them as off-by-default
-- features and an explicit request could try to "enable" them.
M.META_KEYS = {
    schema = true, port = true, name = true, version = true, version_range = true,
    license = true, homepage = true, description = true, source = true,
    scope = true, relocation_policy = true, system_libs = true,
    versions = true, dependencies = true,
    project = true, ports = true, inherit_global = true,
    proxy = true, no_proxy = true,
    url_template = true, strict_versions = true,
    options = true, packages = true, overrides = true,
    abi_surface = true, compat_ring = true, driver_binding = true,
    stdlib_support = true, compiler_policy = true, requires_gcc = true,
    supported_compilers = true, channels = true,
    extract_paths = true, aliases = true, tags = true, abi = true,
    target = true, compiler = true, facts = true,
    build_system = true, page_size_sensitive = true,
}

-- Hydrate a port's `build.lua` table with authoritative static metadata from
-- its sibling `features.yaml`. `features.yaml` is the single source of truth
-- for declarative metadata (`port`, `version`, `license`, `homepage`,
-- `description`, `abi_surface`, `stdlib_support`, `dependencies`, `source`, ...),
-- keeping `build.lua` purely focused on build behavior.
function M.hydrate_spec(spec, fspec, fallbackName)
    if type(spec) ~= "table" then return spec end
    if type(fspec) == "table" then
        if fspec.port ~= nil then spec.name = tostring(fspec.port)
        elseif fspec.name ~= nil then spec.name = tostring(fspec.name) end
        if fspec.version ~= nil then spec.version = tostring(fspec.version) end
        if fspec.version_range ~= nil then spec.version_range = tostring(fspec.version_range) end
        if fspec.license ~= nil then spec.license = tostring(fspec.license) end
        if fspec.homepage ~= nil then spec.homepage = tostring(fspec.homepage) end
        if fspec.description ~= nil then spec.description = tostring(fspec.description) end
        if fspec.abi_surface ~= nil then spec.abi_surface = tostring(fspec.abi_surface) end
        if fspec.compat_ring ~= nil then spec.compat_ring = fspec.compat_ring end
        if fspec.driver_binding ~= nil then spec.driver_binding = tostring(fspec.driver_binding) end
        if fspec.compiler_policy ~= nil then spec.compiler_policy = tostring(fspec.compiler_policy) end
        if fspec.scope ~= nil then spec.scope = tostring(fspec.scope) end
        if fspec.relocation_policy ~= nil then spec.relocation_policy = tostring(fspec.relocation_policy) end
        if fspec.page_size_sensitive ~= nil then spec.page_size_sensitive = fspec.page_size_sensitive == true end
        if type(fspec.aliases) == "table" then spec.aliases = util.deepcopy(fspec.aliases) end
        if type(fspec.stdlib_support) == "table" then spec.stdlib_support = util.deepcopy(fspec.stdlib_support) end
        if type(fspec.system_libs) == "table" then spec.system_libs = util.deepcopy(fspec.system_libs) end
        if type(fspec.channels) == "table" then spec.channels = util.deepcopy(fspec.channels) end
        if type(fspec.source) == "table" then
            spec.source = util.merge(util.deepcopy(fspec.source), spec.source or {})
        end
        if type(fspec.dependencies) == "table" then
            spec.dependencies = util.uniq(util.concat(fspec.dependencies, spec.dependencies or {}))
        end
        spec._meta = fspec
    end
    if not spec.name and fallbackName then
        spec.name = fallbackName
    end
    if not spec.dependencies then
        spec.dependencies = {}
    end
    return spec
end

-- "openssl:shared", "-openssl:shared" (disable), "shared" (global)
function M.parse_spec(spec)
    spec = tostring(spec)
    local disable = false
    if spec:sub(1, 1) == "-" then
        disable = true
        spec = spec:sub(2)
    end
    local port, feature = spec:match("^([^:]+):(.+)$")
    if not port then
        port, feature = "*", spec
    end
    return port, feature, disable
end

function M.add_request(requests, spec)
    local port, feature, disable = M.parse_spec(spec)
    local entry = requests[port] or { enable = {}, disable = {} }
    entry[disable and "disable" or "enable"][#entry[disable and "disable" or "enable"] + 1] = feature
    requests[port] = entry
    return requests
end

function M.from_yaml(value)
    -- Accepted shapes:
    --   features: [openssl:shared, -openssl:no-shared]
    --   features: {openssl: [shared, no-tests]}
    --   features: {openssl: {enable: [...], disable: [...]}}
    local requests = {}
    local f = (value or {}).features
    if type(f) == "table" then
        if f[1] ~= nil then
            for _, s in ipairs(f) do
                M.add_request(requests, s)
            end
        else
            for port, def in pairs(f) do
                if type(def) == "table" and (def.enable or def.disable) then
                    for _, x in ipairs(def.enable or {}) do
                        M.add_request(requests, port .. ":" .. x)
                    end
                    for _, x in ipairs(def.disable or {}) do
                        M.add_request(requests, "-" .. port .. ":" .. x)
                    end
                elseif type(def) == "table" then
                    for _, x in ipairs(def) do
                        local xs = tostring(x)
                        if xs:sub(1, 1) == "-" then
                            M.add_request(requests, "-" .. port .. ":" .. xs:sub(2))
                        else
                            M.add_request(requests, port .. ":" .. xs)
                        end
                    end
                elseif type(def) == "string" then
                    if def:sub(1, 1) == "-" then
                        M.add_request(requests, "-" .. port .. ":" .. def:sub(2))
                    else
                        M.add_request(requests, port .. ":" .. def)
                    end
                end
            end
        end
    end
    return requests
end

local function appendList(dst, src)
    if type(src) == "string" then
        dst[#dst + 1] = src
    elseif type(src) == "table" then
        if src[1] ~= nil then
            for _, v in ipairs(src) do
                dst[#dst + 1] = tostring(v)
            end
        else
            for k, v in pairs(src) do
                dst[#dst + 1] = tostring(k) .. "=" .. tostring(v)
            end
        end
    end
end

function M.resolve(spec, port_name, requests)
    spec = spec or {}
    requests = requests or {}
    local defs = spec.features or spec
    if type(defs) ~= "table" then
        defs = {}
    end
    local global = requests["*"] or {}
    local localReq = requests[port_name] or {}
    local explicit = {}

    for _, f in ipairs(global.enable or {}) do
        explicit[f] = true
    end
    for _, f in ipairs(localReq.enable or {}) do
        explicit[f] = true
    end

    local validDefs = {}
    local enabled = {}
    for name, def in pairs(defs) do
        if not M.META_KEYS[name] and type(def) == "table" then
            validDefs[name] = def
            if def.default == true then
                enabled[name] = true
            end
        end
    end
    -- Apply in strict specificity order:
    --   defaults -> global.enable -> global.disable -> localReq.enable -> localReq.disable
    -- Global wildcard requests only apply when the port actually defines that
    -- feature (so `-f shared` on an umbrella graph does not crash on header/tool deps).
    for _, f in ipairs(global.enable or {}) do
        if validDefs[f] then
            enabled[f] = true
        end
    end
    for _, f in ipairs(global.disable or {}) do
        enabled[f] = nil
    end
    for _, f in ipairs(localReq.enable or {}) do
        if not validDefs[f] then
            error("unknown feature '" .. port_name .. ":" .. tostring(f) .. "'")
        end
        enabled[f] = true
    end
    for _, f in ipairs(localReq.disable or {}) do
        enabled[f] = nil
    end

    -- Conflict resolution: explicit choices win over defaults; two conflicting
    -- explicit choices are an error rather than a silent surprise. Iterate in
    -- deterministic sorted key order.
    for _, name in ipairs(util.keys(enabled)) do
        if enabled[name] then
            local def = validDefs[name] or {}
            for _, other in ipairs(def.conflicts or {}) do
                if enabled[other] then
                    if explicit[name] and explicit[other] then
                        error("conflicting features '" .. name .. "' and '" .. other ..
                              "' for " .. port_name)
                    elseif explicit[name] then
                        enabled[other] = nil
                    elseif explicit[other] then
                        enabled[name] = nil
                    else
                        enabled[other] = nil
                    end
                end
            end
        end
    end

    local args, defines, requires, provides, env = {}, {}, {}, {}, {}
    for _, name in ipairs(util.keys(enabled)) do
        local def = validDefs[name] or {}
        appendList(args, def.args)
        appendList(defines, def.defines)
        appendList(requires, def.requires)
        appendList(provides, def.provides)
        if type(def.env) == "table" then
            for k, v in pairs(def.env) do
                if type(k) == "number" then
                    local ek, ev = tostring(v):match("^([^=]+)=(.*)$")
                    if ek then
                        env[ek] = ev
                    else
                        env[tostring(v)] = ""
                    end
                else
                    env[k] = tostring(v)
                end
            end
        end
    end

    local list = util.keys(enabled)
    return {
        enabled = enabled,
        list = list,
        args = args,
        env = env,
        defines = defines,
        requires = requires,
        provides = provides,
        hash = table.concat(list, ","),
    }
end

function M.describe(spec, port_name)
    local lines = {}
    local defs = (spec or {}).features or spec or {}
    for _, name in ipairs(util.keys(defs)) do
        local def = defs[name]
        if not M.META_KEYS[name] and type(def) == "table" then
            lines[#lines + 1] = string.format("  %-18s %-8s %s", name,
                def.default and "[on]" or "[off]", def.description or "")
        end
    end
    return "Features for " .. tostring(port_name) .. ":\n" .. table.concat(lines, "\n")
end

return M
