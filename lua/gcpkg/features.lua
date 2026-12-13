-- Feature resolution.
--
-- Each library owns ONE features.yaml (declarative data) and ONE build.lua
-- (behaviour). A feature may inject configure args, environment variables,
-- defines, extra port requirements and "provides" tags. Lua build scripts read
-- the resolved aggregate (ctx.feature_args(), ctx.features), so YAML can tune a
-- build without touching the build script -- and without touching gcpkg itself.
local util = require("gcpkg.util")
local bus = require("gcpkg.bus")
local M = {}

-- Generic top-level metadata keys in features.yaml (domain plugins may add
-- extra keys via `bus.register_hook("feature_meta_keys", ...)`).
M.META_KEYS = {
    schema = true, port = true, name = true, version = true, version_range = true,
    license = true, homepage = true, description = true, source = true,
    scope = true, relocation_policy = true, system_libs = true,
    versions = true, dependencies = true,
    build_dependencies = true, runtime_dependencies = true,
    project = true, ports = true, inherit_global = true,
    url_template = true, strict_versions = true,
    options = true, packages = true, overrides = true,
    abi_surface = true, compat_ring = true,
    channels = true, channel = true, build_system = true,
    plugin = true, toolchain_driver = true,
    platform = true, probe_defaults = true, binary = true,
    relocate = true, provider = true, providers = true,
    extract_paths = true, aliases = true, tags = true, abi = true, facts = true,
    executable = true, run_mode = true,
}

local _metaCache = nil
local _metaCacheVer = -1

local function is_meta_key(k)
    if M.META_KEYS[k] then return true end
    local curVer = bus._hookVersion or 0
    if _metaCacheVer ~= curVer or not _metaCache then
        _metaCache = {}
        for _, list in ipairs(bus.collect("feature_meta_keys") or {}) do
            if type(list) == "table" then
                for _, mk in ipairs(list) do _metaCache[mk] = true end
            end
        end
        _metaCacheVer = curVer
    end
    return _metaCache[k] == true
end

function M.hydrate_spec(spec, fspec, fallbackName)
    if type(spec) ~= "table" then return spec end
    if type(fspec) == "table" then
        if fspec.port ~= nil then spec.name = tostring(fspec.port)
        elseif fspec.name ~= nil then spec.name = tostring(fspec.name) end
        for k, v in pairs(fspec) do
            if k ~= "features" and k ~= "port" and k ~= "name" and k ~= "source"
               and k ~= "dependencies" and k ~= "build_dependencies" and k ~= "runtime_dependencies"
               and is_meta_key(k) and v ~= nil then
                if type(v) == "table" then
                    spec[k] = util.deepcopy(v)
                elseif type(v) == "boolean" or type(v) == "number" then
                    spec[k] = v
                else
                    spec[k] = tostring(v)
                end
            end
        end
        if type(fspec.source) == "table" then
            spec.source = util.merge(util.deepcopy(fspec.source), spec.source or {})
        end
        if type(fspec.dependencies) == "table" then
            spec.dependencies = util.uniq(util.concat(fspec.dependencies, spec.dependencies or {}))
        end
        if type(fspec.build_dependencies) == "table" then
            spec.build_dependencies = util.uniq(util.concat(fspec.build_dependencies, spec.build_dependencies or {}))
        end
        if type(fspec.runtime_dependencies) == "table" then
            spec.runtime_dependencies = util.uniq(util.concat(fspec.runtime_dependencies, spec.runtime_dependencies or {}))
        end
        spec._meta = fspec
    end
    if not spec.name and fallbackName then
        spec.name = fallbackName
    end
    if not spec.dependencies then
        spec.dependencies = {}
    end
    if not spec.build_dependencies then
        spec.build_dependencies = {}
    end
    if not spec.runtime_dependencies then
        spec.runtime_dependencies = {}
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
    local hasFeaturesSubtable = (type(spec.features) == "table")
    local defs = hasFeaturesSubtable and spec.features or spec
    if type(defs) ~= "table" then
        defs = {}
    end
    -- Only skip META_KEYS when resolving a legacy flat root features.yaml without
    -- an explicit `features:` subtable; inside `features:` any feature name
    -- (including `binary`, `source`, `channel`, `platform`, etc.) is valid!
    local skipMeta = (not hasFeaturesSubtable) and (spec.schema ~= nil or spec.port ~= nil or spec.name ~= nil)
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
        if (not skipMeta or not is_meta_key(name)) and type(def) == "table" then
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

    local args, defines, requires, buildRequires, runtimeRequires, provides, env = {}, {}, {}, {}, {}, {}, {}
    for _, name in ipairs(util.keys(enabled)) do
        local def = validDefs[name] or {}
        appendList(args, def.args)
        appendList(defines, def.defines)
        appendList(requires, def.requires)
        appendList(buildRequires, def.build_requires)
        appendList(runtimeRequires, def.runtime_requires)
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
        build_requires = buildRequires,
        runtime_requires = runtimeRequires,
        provides = provides,
        hash = table.concat(list, ","),
    }
end

function M.describe(spec, port_name)
    local lines = {}
    local hasFeaturesSubtable = type(spec) == "table" and type(spec.features) == "table"
    local defs = hasFeaturesSubtable and spec.features or (spec or {})
    local skipMeta = (not hasFeaturesSubtable) and type(spec) == "table" and (spec.schema ~= nil or spec.port ~= nil or spec.name ~= nil)
    for _, name in ipairs(util.keys(defs)) do
        local def = defs[name]
        if (not skipMeta or not is_meta_key(name)) and type(def) == "table" then
            lines[#lines + 1] = string.format("  %-18s %-8s %s", name,
                def.default and "[on]" or "[off]", def.description or "")
        end
    end
    return "Features for " .. tostring(port_name) .. ":\n" .. table.concat(lines, "\n")
end

return M
