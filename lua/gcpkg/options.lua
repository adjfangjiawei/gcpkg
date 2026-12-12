-- Per-package project options & overrides.
--
-- Keeps build choices (linkage, build type, CMake defines, Meson options,
-- configure/build args, Make vars, env flags, source/version overrides,
-- dependency overrides, hooks, exports) out of hardcoded ports/<name>/build.lua
-- and inside the project's gcpkg.yaml / gcpkg.lua / CLI flags.
local util = require("gcpkg.util")
local json = require("gcpkg.json")
local M = {}

local SOURCE_KEYS = {
    "url", "sha256", "git", "ref", "tag", "commit", "branch",
    "dir", "strip", "submodules", "url_template",
}

local MAP_KEYS = {
    defines = true, options = true, vars = true, env = true,
    source = true, exports = true, custom = true, dep_providers = true,
}

local RESERVED_PORT_KEYS = {
    name = true, version = true, kind = true, build_type = true,
    linkage = true, shared = true, static = true, pic = true,
    generator = true, source_subdir = true, subdir = true,
    install_target = true, jobs = true, configure_budget = true,
    cmake_no_probe = true, skip_post_install = true, skip_tests = true,
    verify = true, strict_versions = true,
    source = true, url = true, sha256 = true, git = true, ref = true,
    tag = true, commit = true, branch = true, dir = true, strip = true,
    submodules = true, url_template = true,
    defines = true, remove_defines = true,
    options = true, meson_options = true, remove_options = true,
    args = true, configure_args = true, build_args = true, remove_args = true,
    vars = true, targets = true,
    env = true, cflags = true, cxxflags = true, cppflags = true, ldflags = true,
    dependencies = true, add_dependencies = true, extra_dependencies = true,
    remove_dependencies = true, dep_providers = true, features = true,
    patches = true, pre_build_cmd = true, post_install_cmd = true,
    exports = true, backend = true, custom = true,
}

local LIST_KEYS = {
    args = true, build_args = true, remove_args = true,
    remove_defines = true, remove_options = true,
    add_dependencies = true, remove_dependencies = true,
    targets = true, patches = true,
    pre_build_cmd = true, post_install_cmd = true,
}

-- Options that affect the installed artifacts / ABI and therefore participate
-- in the variant store key & cache fingerprint.
local BUILD_AFFECTING_KEYS = {
    "source", "kind", "build_type", "linkage", "pic",
    "defines", "remove_defines",
    "options", "remove_options",
    "args", "build_args", "remove_args",
    "vars", "targets", "install_target",
    "generator", "source_subdir",
    "env", "cflags", "cxxflags", "cppflags", "ldflags",
    "dependencies", "add_dependencies", "remove_dependencies", "dep_providers",
    "patches", "pre_build_cmd", "post_install_cmd",
    "cmake_no_probe", "skip_post_install", "skip_tests",
    "exports", "custom",
}

local function is_sequence(t)
    if type(t) ~= "table" then return false end
    local n = 0
    for k in pairs(t) do
        if type(k) ~= "number" or k < 1 or k % 1 ~= 0 then
            return false
        end
        if k > n then n = k end
    end
    return n > 0
end

local function to_list(v)
    if v == nil then return nil end
    if type(v) == "table" then
        if is_sequence(v) then
            local out = {}
            for i = 1, #v do out[i] = v[i] end
            return out
        end
        if next(v) == nil then return {} end
        return { v }
    end
    return { tostring(v) }
end

local function parse_scalar(s)
    if type(s) ~= "string" then return s end
    if s == "true" then return true end
    if s == "false" then return false end
    if s == "null" or s == "~" then return nil end
    local n = tonumber(s)
    if n and tostring(n) == s then return n end
    return s
end

-- Deterministic 64-bit FNV-1a hex digest (12 hex chars) using Lua 5.4 bitwise ops.
function M.short_hash(text)
    local s = tostring(text or "")
    local h1 = 0x811c9dc5
    local h2 = 0x050c5d1f
    for i = 1, #s do
        local b = s:byte(i)
        h1 = ((h1 ~ b) * 0x01000193) & 0xffffffff
        h2 = ((h2 ~ (b + (i & 0xff))) * 0x01000193) & 0xffffffff
    end
    return string.format("%08x%04x", h1, h2 & 0xffff)
end

-- Normalize a single port's options table.
function M.normalize_port(raw)
    if type(raw) ~= "table" then
        return {}
    end
    local out = {}

    if raw.version ~= nil and tostring(raw.version) ~= "" then
        out.version = tostring(raw.version)
    end
    if raw.kind ~= nil and tostring(raw.kind) ~= "" then
        out.kind = tostring(raw.kind)
    end
    if raw.build_type ~= nil and tostring(raw.build_type) ~= "" then
        out.build_type = tostring(raw.build_type)
    end
    if raw.generator ~= nil and tostring(raw.generator) ~= "" then
        out.generator = tostring(raw.generator)
    end
    if raw.source_subdir ~= nil or raw.subdir ~= nil then
        out.source_subdir = tostring(raw.source_subdir or raw.subdir)
    end
    if raw.install_target ~= nil then
        out.install_target = tostring(raw.install_target)
    end
    if raw.jobs ~= nil then
        out.jobs = tonumber(raw.jobs)
    end
    if raw.configure_budget ~= nil then
        out.configure_budget = tonumber(raw.configure_budget)
    end
    if raw.pic ~= nil then
        out.pic = raw.pic == true or tostring(raw.pic) == "true" or tostring(raw.pic) == "ON"
    end
    if raw.cmake_no_probe ~= nil then
        out.cmake_no_probe = raw.cmake_no_probe ~= false and tostring(raw.cmake_no_probe) ~= "false"
    end
    if raw.skip_post_install ~= nil then
        out.skip_post_install = raw.skip_post_install == true or tostring(raw.skip_post_install) == "true"
    end
    if raw.skip_tests ~= nil then
        out.skip_tests = raw.skip_tests == true or tostring(raw.skip_tests) == "true"
    end
    if raw.verify ~= nil then
        if raw.verify == false or tostring(raw.verify) == "false" then
            out.skip_post_install = true
        end
    end
    if raw.strict_versions ~= nil then
        out.strict_versions = raw.strict_versions == true or tostring(raw.strict_versions) == "true"
    end

    -- Linkage normalization: linkage / shared / static
    if raw.linkage ~= nil and tostring(raw.linkage) ~= "" then
        local l = tostring(raw.linkage):lower()
        if l == "static" or l == "shared" or l == "both" then
            out.linkage = l
        else
            error("invalid linkage '" .. tostring(raw.linkage) .. "' (expected static|shared|both)")
        end
    elseif raw.shared ~= nil or raw.static ~= nil then
        local sh = raw.shared == true or tostring(raw.shared) == "true"
        local st = raw.static == true or tostring(raw.static) == "true"
        if sh and st then
            out.linkage = "both"
        elseif sh then
            out.linkage = "shared"
        elseif st then
            out.linkage = "static"
        elseif raw.shared == false or tostring(raw.shared) == "false" then
            out.linkage = "static"
        elseif raw.static == false or tostring(raw.static) == "false" then
            out.linkage = "shared"
        end
    end

    -- Source overrides (either nested `source: {...}` or top-level `url:`/`git:`/...)
    local src = type(raw.source) == "table" and util.deepcopy(raw.source) or {}
    for _, k in ipairs(SOURCE_KEYS) do
        if raw[k] ~= nil then
            src[k] = raw[k]
        end
    end
    if next(src) ~= nil then
        out.source = src
    end

    -- CMake defines
    if type(raw.defines) == "table" then
        local d = {}
        for k, v in pairs(raw.defines) do
            d[tostring(k)] = v
        end
        if next(d) ~= nil then out.defines = d end
    end
    if raw.remove_defines ~= nil then
        out.remove_defines = to_list(raw.remove_defines)
    end

    -- Meson options (`options` or `meson_options`)
    local mo = {}
    if type(raw.meson_options) == "table" then
        for k, v in pairs(raw.meson_options) do mo[tostring(k)] = v end
    end
    if type(raw.options) == "table" then
        for k, v in pairs(raw.options) do mo[tostring(k)] = v end
    end
    if next(mo) ~= nil then out.options = mo end
    if raw.remove_options ~= nil then
        out.remove_options = to_list(raw.remove_options)
    end

    -- Raw configure / build / remove args
    local args = {}
    for _, a in ipairs(to_list(raw.configure_args) or {}) do args[#args + 1] = tostring(a) end
    for _, a in ipairs(to_list(raw.args) or {}) do args[#args + 1] = tostring(a) end
    if #args > 0 then out.args = args end

    if raw.build_args ~= nil then
        out.build_args = util.map(to_list(raw.build_args), tostring)
    end
    if raw.remove_args ~= nil then
        out.remove_args = util.map(to_list(raw.remove_args), tostring)
    end

    -- Make vars / targets
    if type(raw.vars) == "table" then
        local vars = {}
        for k, v in pairs(raw.vars) do vars[tostring(k)] = tostring(v) end
        if next(vars) ~= nil then out.vars = vars end
    end
    if raw.targets ~= nil then
        out.targets = util.map(to_list(raw.targets), tostring)
    end

    -- Environment & flag shorthands
    if type(raw.env) == "table" then
        local e = {}
        for k, v in pairs(raw.env) do e[tostring(k)] = tostring(v) end
        if next(e) ~= nil then out.env = e end
    end
    for _, fk in ipairs({ "cflags", "cxxflags", "cppflags", "ldflags" }) do
        if raw[fk] ~= nil then
            if type(raw[fk]) == "table" then
                out[fk] = table.concat(util.map(raw[fk], tostring), " ")
            else
                out[fk] = tostring(raw[fk])
            end
        end
    end

    -- Dependency overrides
    if raw.dependencies ~= nil then
        out.dependencies = to_list(raw.dependencies) or {}
    end
    local addDeps = {}
    for _, d in ipairs(to_list(raw.add_dependencies) or {}) do addDeps[#addDeps + 1] = d end
    for _, d in ipairs(to_list(raw.extra_dependencies) or {}) do addDeps[#addDeps + 1] = d end
    if #addDeps > 0 then out.add_dependencies = addDeps end
    if raw.remove_dependencies ~= nil then
        out.remove_dependencies = util.map(to_list(raw.remove_dependencies), tostring)
    end
    if type(raw.dep_providers) == "table" then
        local dp = {}
        for k, v in pairs(raw.dep_providers) do
            if v ~= nil then dp[tostring(k)] = util.deepcopy(v) end
        end
        if next(dp) ~= nil then out.dep_providers = dp end
    end

    -- Per-port features (kept so port.lua can apply them to requests)
    if raw.features ~= nil then
        out.features = util.deepcopy(raw.features)
    end

    -- Hooks & patches
    if raw.patches ~= nil then
        out.patches = to_list(raw.patches)
    end
    if raw.pre_build_cmd ~= nil then
        out.pre_build_cmd = to_list(raw.pre_build_cmd)
    end
    if raw.post_install_cmd ~= nil then
        out.post_install_cmd = to_list(raw.post_install_cmd)
    end

    -- Exports override
    if type(raw.exports) == "table" then
        out.exports = util.deepcopy(raw.exports)
    end

    -- Named port-specific manifest options (declared in features.yaml `options:`).
    local custom = type(raw.custom) == "table" and util.deepcopy(raw.custom) or {}
    for k, v in pairs(raw) do
        if type(k) == "string" and not RESERVED_PORT_KEYS[k] and v ~= nil then
            custom[k] = util.deepcopy(v)
        end
    end
    if next(custom) ~= nil then
        out.custom = custom
    end

    return out
end

-- Merge two normalized per-port option tables (later overrides earlier).
function M.merge_port(base, over)
    local out = util.deepcopy(base or {})
    if type(over) ~= "table" then return out end
    for k, v in pairs(over) do
        if MAP_KEYS[k] and type(v) == "table" and type(out[k]) == "table" then
            out[k] = util.merge(out[k], v)
        elseif LIST_KEYS[k] and type(v) == "table" and type(out[k]) == "table" then
            out[k] = util.concat(out[k], v)
        elseif (k == "cflags" or k == "cxxflags" or k == "cppflags" or k == "ldflags") and
               type(out[k]) == "string" and out[k] ~= "" and type(v) == "string" and v ~= "" then
            out[k] = out[k] .. " " .. v
        else
            out[k] = util.deepcopy(v)
        end
    end
    return out
end

-- Parse a CLI `-o PORT:KEY=VAL` (or `-o KEY=VAL` for global `*`) into a
-- per-port patch table and apply it to `store`.
function M.add_cli(store, spec)
    store = store or {}
    spec = tostring(spec or "")
    local portPart, rest = spec:match("^([^:=]+):(.+)$")
    if not portPart then
        portPart, rest = "*", spec
    end
    local key, op, val = rest:match("^([^+=]+)(%+?=)(.*)$")
    if not key then
        error("invalid --option '" .. spec .. "' (expected PORT:KEY=VALUE)")
    end
    key = util.trim(key)
    local entry = store[portPart] or {}

    local group, sub = key:match("^([%w_]+)%.(.+)$")
    if group then
        entry[group] = type(entry[group]) == "table" and entry[group] or {}
        if group == "defines" or group == "options" or group == "meson_options" or
           group == "vars" or group == "env" then
            entry[group][sub] = val
        elseif group == "source" then
            entry.source[sub] = parse_scalar(val)
        else
            entry[group][sub] = parse_scalar(val)
        end
    else
        if LIST_KEYS[key] or key == "configure_args" or key == "extra_dependencies" then
            local targetKey = key == "configure_args" and "args"
                              or (key == "extra_dependencies" and "add_dependencies" or key)
            entry[targetKey] = type(entry[targetKey]) == "table" and entry[targetKey] or {}
            if op == "+=" or #entry[targetKey] > 0 then
                entry[targetKey][#entry[targetKey] + 1] = val
            else
                entry[targetKey] = { val }
            end
        elseif key == "dependencies" then
            entry.dependencies = util.split(val, ",")
        elseif key == "features" then
            entry.features = type(entry.features) == "table" and entry.features or {}
            for _, f in ipairs(util.split(val, ",")) do
                entry.features[#entry.features + 1] = util.trim(f)
            end
        elseif key == "url" or key == "sha256" or key == "git" or key == "ref" or
               key == "tag" or key == "commit" or key == "branch" or key == "dir" or
               key == "url_template" then
            entry.source = type(entry.source) == "table" and entry.source or {}
            entry.source[key] = val
        else
            entry[key] = parse_scalar(val)
        end
    end

    store[portPart] = M.normalize_port(entry)
    return store
end

local function coerce_option_value(portName, optName, def, rawVal)
    local t = tostring(def.type or "string"):lower()
    if t == "bool" or t == "boolean" then
        if type(rawVal) == "boolean" then return rawVal end
        local s = tostring(rawVal):lower()
        if s == "true" or s == "on" or s == "1" or s == "yes" or s == "enabled" then return true end
        if s == "false" or s == "off" or s == "0" or s == "no" or s == "disabled" then return false end
        error("option '" .. tostring(portName) .. ":" .. tostring(optName) ..
              "' expects boolean, got '" .. tostring(rawVal) .. "'")
    elseif t == "int" or t == "integer" or t == "number" then
        local n = tonumber(rawVal)
        if not n then
            error("option '" .. tostring(portName) .. ":" .. tostring(optName) ..
                  "' expects number, got '" .. tostring(rawVal) .. "'")
        end
        if t == "int" or t == "integer" then
            return math.tointeger(math.floor(n)) or n
        end
        return n
    elseif t == "enum" then
        local s = tostring(rawVal)
        if type(def.values) == "table" and #def.values > 0 then
            for _, allowed in ipairs(def.values) do
                if tostring(allowed) == s or tostring(allowed):lower() == s:lower() then
                    return tostring(allowed)
                end
            end
            error("option '" .. tostring(portName) .. ":" .. tostring(optName) ..
                  "' has invalid value '" .. s .. "' (allowed: " ..
                  table.concat(util.map(def.values, tostring), ", ") .. ")")
        end
        return s
    elseif t == "list" then
        if type(rawVal) == "table" then
            return table.concat(util.map(rawVal, tostring), tostring(def.sep or ","))
        end
        return tostring(rawVal)
    end
    return tostring(rawVal)
end

local function is_truthy_for_requires(val)
    if val == true then return true end
    if val == false or val == nil then return false end
    local s = tostring(val):lower()
    return s ~= "" and s ~= "none" and s ~= "off" and s ~= "false" and s ~= "0" and s ~= "disabled" and s ~= "no"
end

-- Evaluate a port's declarative `options:` schema from features.yaml against
-- project-configured `portOpts`.
function M.resolve_manifest(fspec, portName, portOpts)
    local res = {
        values = {},
        overridden = {},
        defines = {},
        override_defines = {},
        meson_options = {},
        override_meson_options = {},
        args = {},
        override_args = {},
        vars = {},
        override_vars = {},
        gn_args = {},
        override_gn_args = {},
        env = {},
        override_env = {},
        cpp_defines = {},
        requires = {},
    }
    local schema = type(fspec) == "table" and type(fspec.options) == "table" and fspec.options or nil
    if not schema then return res end
    portOpts = portOpts or {}
    local custom = type(portOpts.custom) == "table" and portOpts.custom or {}

    for _, optName in ipairs(util.keys(schema)) do
        local def = schema[optName]
        if type(def) == "table" then
            local userVal = custom[optName]
            if userVal == nil then
                if optName == "shared" and portOpts.linkage ~= nil then
                    userVal = (portOpts.linkage == "shared" or portOpts.linkage == "both")
                elseif optName == "static" and portOpts.linkage ~= nil then
                    userVal = (portOpts.linkage == "static" or portOpts.linkage == "both")
                elseif optName == "build_type" and portOpts.build_type ~= nil then
                    userVal = portOpts.build_type
                elseif optName == "pic" and portOpts.pic ~= nil then
                    userVal = portOpts.pic
                end
            end
            local isOverridden = (userVal ~= nil)
            local rawVal
            if isOverridden then rawVal = userVal else rawVal = def.default end
            if rawVal ~= nil then
                local val = coerce_option_value(portName, optName, def, rawVal)
                res.values[optName] = val
                if isOverridden then res.overridden[optName] = val end

                if def.define then
                    local k = tostring(def.define)
                    local v
                    if type(val) == "boolean" then
                        v = val and tostring(def.on_value or "ON") or tostring(def.off_value or "OFF")
                    else
                        v = tostring(val)
                    end
                    res.defines[k] = v
                    if isOverridden then res.override_defines[k] = v end
                end

                if def.meson then
                    local k = tostring(def.meson)
                    local v
                    if type(val) == "boolean" then
                        v = val and tostring(def.on_value or "true") or tostring(def.off_value or "false")
                    else
                        v = tostring(val)
                    end
                    res.meson_options[k] = v
                    if isOverridden then res.override_meson_options[k] = v end
                end

                local emitted = {}
                if def.enable then
                    if type(val) == "boolean" then
                        emitted[#emitted + 1] = (val and "--enable-" or "--disable-") .. tostring(def.enable)
                    elseif tostring(val) ~= "" then
                        emitted[#emitted + 1] = "--enable-" .. tostring(def.enable) .. "=" .. tostring(val)
                    end
                end
                if def.with then
                    if type(val) == "boolean" then
                        emitted[#emitted + 1] = (val and "--with-" or "--without-") .. tostring(def.with)
                    elseif tostring(val) ~= "" then
                        emitted[#emitted + 1] = "--with-" .. tostring(def.with) .. "=" .. tostring(val)
                    end
                end
                if def.on_args or def.off_args then
                    local srcArgs = val == true and def.on_args or (val == false and def.off_args or nil)
                    for _, a in ipairs(to_list(srcArgs) or {}) do
                        emitted[#emitted + 1] = tostring(a)
                    end
                elseif def.flag then
                    if type(val) == "boolean" then
                        if val then emitted[#emitted + 1] = tostring(def.flag) end
                    elseif tostring(val) ~= "" then
                        local fl = tostring(def.flag)
                        if fl:find("{value}", 1, true) then
                            emitted[#emitted + 1] = (fl:gsub("{value}", function() return tostring(val) end))
                        else
                            emitted[#emitted + 1] = fl .. "=" .. tostring(val)
                        end
                    end
                end
                for _, a in ipairs(emitted) do
                    res.args[#res.args + 1] = a
                    if isOverridden then res.override_args[#res.override_args + 1] = a end
                end

                if def.var then
                    local k = tostring(def.var)
                    local v
                    if type(val) == "boolean" then
                        v = val and tostring(def.on_value or "1") or tostring(def.off_value or "0")
                    else
                        v = tostring(val)
                    end
                    res.vars[k] = v
                    if isOverridden then res.override_vars[k] = v end
                end

                if def.gn then
                    local expr
                    if type(val) == "boolean" then
                        expr = tostring(def.gn) .. "=" .. (val and "true" or "false")
                    elseif type(val) == "number" then
                        expr = tostring(def.gn) .. "=" .. tostring(val)
                    else
                        expr = tostring(def.gn) .. '="' .. tostring(val) .. '"'
                    end
                    res.gn_args[#res.gn_args + 1] = expr
                    if isOverridden then res.override_gn_args[#res.override_gn_args + 1] = expr end
                end

                if def.env then
                    local k = tostring(def.env)
                    res.env[k] = tostring(val)
                    if isOverridden then res.override_env[k] = tostring(val) end
                end

                if def.defines_cpp then
                    if type(def.defines_cpp) == "table" then
                        if val == true then
                            for _, d in ipairs(def.defines_cpp) do
                                res.cpp_defines[#res.cpp_defines + 1] = tostring(d)
                            end
                        end
                    elseif val == true then
                        res.cpp_defines[#res.cpp_defines + 1] = tostring(def.defines_cpp)
                    elseif type(val) == "string" and val ~= "" then
                        res.cpp_defines[#res.cpp_defines + 1] = tostring(def.defines_cpp) .. "=" .. val
                    end
                end

                if def.requires and is_truthy_for_requires(val) then
                    for _, dep in ipairs(to_list(def.requires) or {}) do
                        res.requires[#res.requires + 1] = tostring(dep)
                    end
                elseif def.off_requires and val == false then
                    for _, dep in ipairs(to_list(def.off_requires) or {}) do
                        res.requires[#res.requires + 1] = tostring(dep)
                    end
                end
            end
        end
    end
    res.requires = util.uniq(res.requires)
    return res
end

function M.describe_manifest(fspec, portName)
    local schema = type(fspec) == "table" and type(fspec.options) == "table" and fspec.options or nil
    if not schema or next(schema) == nil then
        return "Options for " .. tostring(portName) .. ": (generic overrides supported: shared, build_type, defines, options, args, vars, env)"
    end
    local lines = { "Options for " .. tostring(portName) .. " (set in gcpkg.yaml `options." .. tostring(portName) .. "` or `-o " .. tostring(portName) .. ":KEY=VAL`):" }
    for _, k in ipairs(util.keys(schema)) do
        local d = schema[k]
        if type(d) == "table" then
            local t = tostring(d.type or "string")
            local function fmtScalar(x)
                if type(x) == "number" and x == math.floor(x) then
                    return string.format("%.0f", x)
                end
                return tostring(x)
            end
            local defStr = d.default == nil and "-" or fmtScalar(d.default)
            local map = d.define and ("-D" .. d.define)
                        or (d.meson and ("-D" .. d.meson))
                        or (d.enable and ("--enable-" .. d.enable))
                        or (d.with and ("--with-" .. d.with))
                        or (d.var and (d.var .. "=..."))
                        or (d.gn and ("gn:" .. d.gn))
                        or (d.flag and tostring(d.flag))
                        or ""
            local extra = ""
            if type(d.values) == "table" and #d.values > 0 then
                extra = extra .. " [" .. table.concat(util.map(d.values, fmtScalar), "|") .. "]"
            end
            if type(d.requires) == "table" and #d.requires > 0 then
                extra = extra .. " (requires: " .. table.concat(util.map(d.requires, tostring), ",") .. ")"
            end
            lines[#lines + 1] = string.format("  %-22s %-6s default=%-10s %-26s %s%s",
                k, t, defStr, map, tostring(d.description or ""), extra)
        end
    end
    return table.concat(lines, "\n")
end

local function absorb_map(out, tbl)
    if type(tbl) ~= "table" or is_sequence(tbl) then
        return
    end
    for portName, def in pairs(tbl) do
        if type(def) == "table" then
            local norm = M.normalize_port(def)
            if next(norm) ~= nil then
                out[tostring(portName)] = M.merge_port(out[tostring(portName)], norm)
            end
        elseif type(def) == "string" and portName ~= "*" then
            out[tostring(portName)] = M.merge_port(out[tostring(portName)],
                                                   M.normalize_port({ version = def }))
        end
    end
end

local function absorb_dependencies(out, deps)
    if type(deps) ~= "table" then return end
    if is_sequence(deps) then
        for _, item in ipairs(deps) do
            if type(item) == "table" then
                local name = tostring(item.name or item[1] or "")
                if name ~= "" then
                    local norm = M.normalize_port(item)
                    if next(norm) ~= nil then
                        out[name] = M.merge_port(out[name], norm)
                    end
                end
            end
        end
    else
        for name, v in pairs(deps) do
            if type(v) == "table" then
                local norm = M.normalize_port(v)
                if next(norm) ~= nil then
                    out[tostring(name)] = M.merge_port(out[tostring(name)], norm)
                end
            end
        end
    end
end

-- Extract unified per-port options map from project YAML, project Lua, and CLI.
-- Precedence (lowest to highest):
--   gcpkg.yaml (packages/options/overrides -> inline dependencies)
--   -> gcpkg.lua (packages/options/overrides -> inline dependencies)
--   -> CLI (-o / --option)
function M.from_project(y, luaSpec, cliOpts)
    local out = {}
    if type(y) == "table" then
        absorb_map(out, y.packages)
        absorb_map(out, y.options)
        absorb_map(out, y.overrides)
        absorb_map(out, y.package_options)
        absorb_dependencies(out, y.dependencies)
        if y.strict_versions == true then
            out["*"] = M.merge_port(out["*"], { strict_versions = true })
        end
    end
    if type(luaSpec) == "table" then
        absorb_map(out, luaSpec.packages)
        absorb_map(out, luaSpec.options)
        absorb_map(out, luaSpec.overrides)
        absorb_dependencies(out, luaSpec.dependencies)
    end
    if type(cliOpts) == "table" then
        for portName, def in pairs(cliOpts) do
            local norm = M.normalize_port(def)
            if next(norm) ~= nil then
                out[tostring(portName)] = M.merge_port(out[tostring(portName)], norm)
            end
        end
    end
    return out
end

-- Resolve effective options for one port: global "*" defaults + port-specific + extra.
function M.for_port(allOpts, portName, extra)
    allOpts = allOpts or {}
    local global = allOpts["*"] or {}
    -- Global defaults must never leak a single port's source/version/exports/deps.
    local safeGlobal = util.deepcopy(global)
    safeGlobal.version = nil
    safeGlobal.source = nil
    safeGlobal.dependencies = nil
    safeGlobal.exports = nil
    safeGlobal.source_subdir = nil
    safeGlobal.targets = nil
    safeGlobal.install_target = nil

    local merged = M.merge_port(safeGlobal, allOpts[portName])
    if type(extra) == "table" and next(extra) ~= nil then
        merged = M.merge_port(merged, M.normalize_port(extra))
    end
    return merged
end

-- Extract only the build-affecting portion of a port's options.
function M.build_subset(opt)
    if type(opt) ~= "table" then return {} end
    local sub = {}
    for _, k in ipairs(BUILD_AFFECTING_KEYS) do
        local v = opt[k]
        if v ~= nil then
            if type(v) ~= "table" or next(v) ~= nil then
                sub[k] = v
            end
        end
    end
    return sub
end

function M.has_build_overrides(opt)
    return next(M.build_subset(opt)) ~= nil
end

-- Returns a short deterministic hash string if build-affecting options exist,
-- or nil when using pure defaults (preserving classic `<name>-<version>` keys).
function M.variant_hash(opt, extraTag)
    local sub = M.build_subset(opt)
    if next(sub) == nil and (not extraTag or extraTag == "") then
        return nil
    end
    local payload = json.encode(sub)
    if extraTag and extraTag ~= "" then
        payload = payload .. "|" .. tostring(extraTag)
    end
    -- Parse a provider specification ("llvm@19.1.7[source]", "zlib@1.2.13",
-- or { version = "19.1.7", features = { "source" } }) into normalized form.
function M.parse_provider(name, raw)
    if type(raw) == "table" then
        local out = {
            name = tostring(raw.name or name),
            version = raw.version and tostring(raw.version) or nil,
            features = {},
        }
        if type(raw.features) == "table" then
            for _, f in ipairs(raw.features) do out.features[#out.features + 1] = tostring(f) end
        elseif type(raw.features) == "string" and raw.features ~= "" then
            for _, f in ipairs(util.split(raw.features, ",")) do
                out.features[#out.features + 1] = util.trim(f)
            end
        end
        if raw.mode and tostring(raw.mode) ~= "" then
            out.features[#out.features + 1] = tostring(raw.mode)
        end
        return out
    end
    local s = util.trim(tostring(raw or ""))
    local feats = {}
    local base, bracket = s:match("^(.-)%[([^%]]+)%]$")
    if base then
        s = base
        for _, f in ipairs(util.split(bracket, ",")) do
            local tf = util.trim(f)
            if tf ~= "" then feats[#feats + 1] = tf end
        end
    end
    local p, ver = s:match("^([^@]+)@(.+)$")
    if not p then
        -- Allow shorthand version-only or mode-only spec when key already names the port
        if s == "binary" or s == "source" or s == "static" or s == "shared" then
            feats[#feats + 1] = s
            p, ver = name, nil
        elseif s:match("^%d") or s == "system" then
            p, ver = name, s
        else
            p, ver = (s ~= "" and s or name), nil
        end
    end
    return { name = p, version = ver, features = feats }
end

function M.providers_from_yaml(y)
    local out = {}
    if type(y) ~= "table" or type(y.providers) ~= "table" then return out end
    for k, v in pairs(y.providers) do
        if v ~= nil then
            out[tostring(k)] = M.parse_provider(tostring(k), v)
        end
    end
    return out
end

return M.short_hash(payload)
end

-- Check if `arg` matches a remove_args rule (exact, prefix ending with `*` or `=`).
local function arg_matches_removal(arg, pattern)
    arg = tostring(arg)
    pattern = tostring(pattern)
    if arg == pattern then return true end
    if pattern:sub(-1) == "*" then
        local pfx = pattern:sub(1, -2)
        return arg:sub(1, #pfx) == pfx
    end
    if pattern:sub(-1) == "=" then
        return arg:sub(1, #pattern) == pattern
    end
    -- Also match `--enable-foo` removing `--enable-foo=...`
    if arg:sub(1, #pattern + 1) == pattern .. "=" then
        return true
    end
    return false
end

-- Apply `remove_args` and append `args` to a base argument list.
function M.apply_args(baseArgs, opt)
    opt = opt or {}
    local remove = opt.remove_args or {}
    local out = {}
    for _, a in ipairs(baseArgs or {}) do
        local drop = false
        for _, pat in ipairs(remove) do
            if arg_matches_removal(a, pat) then
                drop = true
                break
            end
        end
        if not drop then
            out[#out + 1] = tostring(a)
        end
    end
    for _, a in ipairs(opt.args or {}) do
        out[#out + 1] = tostring(a)
    end
    return out
end

-- Deduplicate autoconf-style `--enable-X`/`--disable-X` and `--with-X`/`--without-X`
-- (and `--key=val`) flags so the LAST occurrence wins cleanly.
function M.dedup_configure_args(args)
    local function key_of(a)
        a = tostring(a)
        local feat = a:match("^%-%-enable%-([^=]+)") or a:match("^%-%-disable%-([^=]+)")
        if feat then return "feat:" .. feat end
        local with = a:match("^%-%-with%-([^=]+)") or a:match("^%-%-without%-([^=]+)")
        if with then return "with:" .. with end
        local opt = a:match("^%-%-([%w_%-]+)=")
        if opt and opt ~= "extra-cflags" and opt ~= "extra-ldflags" then
            return "opt:" .. opt
        end
        return nil
    end
    local seen, out = {}, {}
    for i = #args, 1, -1 do
        local k = key_of(args[i])
        if k then
            if not seen[k] then
                seen[k] = true
                table.insert(out, 1, tostring(args[i]))
            end
        else
            table.insert(out, 1, tostring(args[i]))
        end
    end
    return out
end

-- Convert feature table in port options into feature request specs for features.lua.
function M.apply_features_to_requests(requests, portName, featSpec)
    if not featSpec then return end
    local features = require("gcpkg.features")
    if type(featSpec) == "string" then
        featSpec = { featSpec }
    end
    if type(featSpec) ~= "table" then return end
    if featSpec.enable or featSpec.disable then
        for _, f in ipairs(featSpec.enable or {}) do
            features.add_request(requests, portName .. ":" .. tostring(f))
        end
        for _, f in ipairs(featSpec.disable or {}) do
            features.add_request(requests, "-" .. portName .. ":" .. tostring(f))
        end
    else
        for _, f in ipairs(featSpec) do
            local s = tostring(f)
            if s:sub(1, 1) == "-" then
                features.add_request(requests, "-" .. portName .. ":" .. s:sub(2))
            else
                features.add_request(requests, portName .. ":" .. s)
            end
        end
    end
end

-- Parse a provider specification ("llvm@19.1.7[source]", "zlib@1.2.13",
-- or { version = "19.1.7", features = { "source" } }) into normalized form.
function M.parse_provider(name, raw)
    if type(raw) == "table" then
        local out = {
            name = tostring(raw.name or name),
            version = raw.version and tostring(raw.version) or nil,
            features = {},
        }
        if type(raw.features) == "table" then
            for _, f in ipairs(raw.features) do out.features[#out.features + 1] = tostring(f) end
        elseif type(raw.features) == "string" and raw.features ~= "" then
            for _, f in ipairs(util.split(raw.features, ",")) do
                out.features[#out.features + 1] = util.trim(f)
            end
        end
        if raw.mode and tostring(raw.mode) ~= "" then
            out.features[#out.features + 1] = tostring(raw.mode)
        end
        return out
    end
    local s = util.trim(tostring(raw or ""))
    local feats = {}
    local base, bracket = s:match("^(.-)%[([^%]]+)%]$")
    if base then
        s = base
        for _, f in ipairs(util.split(bracket, ",")) do
            local tf = util.trim(f)
            if tf ~= "" then feats[#feats + 1] = tf end
        end
    end
    local p, ver = s:match("^([^@]+)@(.+)$")
    if not p then
        -- Allow shorthand version-only or mode-only spec when key already names the port
        if s == "binary" or s == "source" or s == "static" or s == "shared" then
            feats[#feats + 1] = s
            p, ver = name, nil
        elseif s:match("^%d") or s == "system" then
            p, ver = name, s
        else
            p, ver = (s ~= "" and s or name), nil
        end
    end
    return { name = p, version = ver, features = feats }
end

function M.providers_from_yaml(y)
    local out = {}
    if type(y) ~= "table" or type(y.providers) ~= "table" then return out end
    for k, v in pairs(y.providers) do
        if v ~= nil then
            out[tostring(k)] = M.parse_provider(tostring(k), v)
        end
    end
    return out
end

return M
