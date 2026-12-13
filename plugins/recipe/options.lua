-- Per-port options normalization, merging, CLI parsing, and `apply_args` helper
-- for `plugins/recipe` and `plugins/workspace` (Boundary #78).
local util = require("gcpkg.util")
local json = require("gcpkg.json")

local M = {}

local SOURCE_KEYS = { "url", "sha256", "git", "vcs", "repo", "ref", "tag", "commit", "branch", "dir", "strip", "url_template", "extract_paths" }
local MAP_KEYS = { defines = true, options = true, vars = true, env = true, source = true, dep_providers = true, custom = true, exports = true }
local LIST_KEYS = { args = true, build_args = true, remove_args = true, remove_defines = true, remove_options = true, targets = true, add_dependencies = true, remove_dependencies = true, patches = true }
local BUILD_AFFECTING_KEYS = {
    "version", "mode", "kind", "build_type", "linkage", "pic", "generator", "source_subdir",
    "source", "defines", "remove_defines", "options", "remove_options",
    "args", "build_args", "remove_args", "vars", "targets", "install_target",
    "env", "cflags", "cxxflags", "cppflags", "ldflags",
    "dependencies", "add_dependencies", "remove_dependencies", "dep_providers",
    "patches", "custom",
}

local function is_sequence(t)
    if type(t) ~= "table" then return false end
    local n = 0
    for k in pairs(t) do
        if type(k) ~= "number" or k < 1 or k % 1 ~= 0 then return false end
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

function M.short_hash(text)
    local s = tostring(text or "")
    local h1, h2 = 0x811c9dc5, 0x050c5d1f
    for i = 1, #s do
        local b = s:byte(i)
        h1 = ((h1 ~ b) * 0x01000193) & 0xffffffff
        h2 = ((h2 ~ (b + (i & 0xff))) * 0x01000193) & 0xffffffff
    end
    return string.format("%08x%04x", h1, h2 & 0xffff)
end

function M.normalize_port(raw)
    if type(raw) ~= "table" then return {} end
    local out = {}
    for _, k in ipairs({ "version", "mode", "kind", "build_type", "generator", "install_target" }) do
        if raw[k] ~= nil and tostring(raw[k]) ~= "" then out[k] = tostring(raw[k]) end
    end
    if raw.source_subdir or raw.subdir then out.source_subdir = tostring(raw.source_subdir or raw.subdir) end
    if raw.jobs ~= nil then out.jobs = tonumber(raw.jobs) end
    if raw.configure_budget ~= nil then out.configure_budget = tonumber(raw.configure_budget) end
    if raw.pic ~= nil then out.pic = (raw.pic == true or tostring(raw.pic) == "true" or tostring(raw.pic) == "ON") end
    if raw.no_probe ~= nil then out.no_probe = (raw.no_probe ~= false and tostring(raw.no_probe) ~= "false") end
    if raw.skip_post_install ~= nil then out.skip_post_install = (raw.skip_post_install == true or tostring(raw.skip_post_install) == "true") end
    if raw.strict_versions ~= nil then out.strict_versions = (raw.strict_versions == true or tostring(raw.strict_versions) == "true") end
    if raw.allow_network_build ~= nil then out.allow_network_build = (raw.allow_network_build == true or tostring(raw.allow_network_build) == "true") end

    if raw.linkage and tostring(raw.linkage) ~= "" then
        local l = tostring(raw.linkage):lower()
        if l ~= "static" and l ~= "shared" and l ~= "both" then
            error("invalid linkage '" .. tostring(raw.linkage) .. "' (expected static|shared|both)")
        end
        out.linkage = l
    elseif raw.shared ~= nil or raw.static ~= nil then
        local sh = raw.shared == true or tostring(raw.shared) == "true"
        local st = raw.static == true or tostring(raw.static) == "true"
        if sh and st then out.linkage = "both"
        elseif sh then out.linkage = "shared"
        elseif st then out.linkage = "static"
        elseif raw.shared == false or tostring(raw.shared) == "false" then out.linkage = "static"
        elseif raw.static == false or tostring(raw.static) == "false" then out.linkage = "shared" end
    end

    local src = type(raw.source) == "table" and util.deepcopy(raw.source) or {}
    for _, k in ipairs(SOURCE_KEYS) do
        if raw[k] ~= nil then src[k] = raw[k] end
    end
    if next(src) ~= nil then out.source = src end

    for _, mk in ipairs({ "defines", "options", "vars", "env" }) do
        if type(raw[mk]) == "table" and next(raw[mk]) ~= nil then
            local t = {}
            for k, v in pairs(raw[mk]) do t[tostring(k)] = v end
            out[mk] = t
        end
    end
    for _, lk in ipairs({ "remove_defines", "remove_options", "build_args", "remove_args", "targets", "remove_dependencies", "patches" }) do
        if raw[lk] ~= nil then out[lk] = util.map(to_list(raw[lk]) or {}, tostring) end
    end
    local args = {}
    for _, a in ipairs(to_list(raw.configure_args) or {}) do args[#args + 1] = tostring(a) end
    for _, a in ipairs(to_list(raw.args) or {}) do args[#args + 1] = tostring(a) end
    if #args > 0 then out.args = args end

    if raw.dependencies ~= nil then out.dependencies = to_list(raw.dependencies) or {} end
    local addDeps = {}
    for _, d in ipairs(to_list(raw.add_dependencies) or {}) do addDeps[#addDeps + 1] = d end
    for _, d in ipairs(to_list(raw.extra_dependencies) or {}) do addDeps[#addDeps + 1] = d end
    if #addDeps > 0 then out.add_dependencies = addDeps end

    for _, fk in ipairs({ "cflags", "cxxflags", "cppflags", "ldflags" }) do
        if raw[fk] ~= nil then
            out[fk] = type(raw[fk]) == "table" and table.concat(util.map(raw[fk], tostring), " ") or tostring(raw[fk])
        end
    end
    if raw.features ~= nil then out.features = util.deepcopy(raw.features) end
    if type(raw.exports) == "table" then out.exports = util.deepcopy(raw.exports) end
    if type(raw.custom) == "table" and next(raw.custom) ~= nil then out.custom = util.deepcopy(raw.custom) end
    return out
end

function M.merge_port(base, over)
    local out = util.deepcopy(base or {})
    if type(over) ~= "table" then return out end
    for k, v in pairs(over) do
        if MAP_KEYS[k] and type(v) == "table" and type(out[k]) == "table" then
            out[k] = util.merge(out[k], util.deepcopy(v))
        elseif LIST_KEYS[k] and type(v) == "table" and type(out[k]) == "table" then
            out[k] = util.concat(out[k], v)
        elseif (k == "cflags" or k == "cxxflags" or k == "cppflags" or k == "ldflags")
            and type(out[k]) == "string" and out[k] ~= "" and type(v) == "string" and v ~= "" then
            out[k] = out[k] .. " " .. v
        else
            out[k] = util.deepcopy(v)
        end
    end
    return out
end

function M.add_cli(store, spec)
    store = store or {}
    spec = tostring(spec or "")
    local portPart, rest = spec:match("^([^:=]+):(.+)$")
    if not portPart then portPart, rest = "*", spec end
    local key, op, val = rest:match("^([^+=]+)(%+?=)(.*)$")
    if not key then error("invalid --option '" .. spec .. "' (expected PORT:KEY=VALUE)") end
    key = util.trim(key)
    local entry = store[portPart] or {}
    local group, sub = key:match("^([%w_]+)%.(.+)$")
    if group then
        entry[group] = type(entry[group]) == "table" and entry[group] or {}
        entry[group][sub] = (group == "defines" or group == "options" or group == "vars" or group == "env") and val or parse_scalar(val)
    elseif LIST_KEYS[key] or key == "configure_args" or key == "extra_dependencies" then
        local targetKey = (key == "configure_args" and "args") or (key == "extra_dependencies" and "add_dependencies") or key
        entry[targetKey] = type(entry[targetKey]) == "table" and entry[targetKey] or {}
        if op == "+=" then entry[targetKey][#entry[targetKey] + 1] = val
        else entry[targetKey] = { val } end
    elseif key == "cflags" or key == "cxxflags" or key == "cppflags" or key == "ldflags" then
        entry[key] = (op == "+=" and type(entry[key]) == "string" and entry[key] ~= "") and (entry[key] .. " " .. val) or val
    else
        entry[key] = parse_scalar(val)
    end
    store[portPart] = M.normalize_port(entry)
    return store
end

function M.build_subset(opt)
    if type(opt) ~= "table" then return {} end
    local sub = {}
    for _, k in ipairs(BUILD_AFFECTING_KEYS) do
        local v = opt[k]
        if v ~= nil and (type(v) ~= "table" or next(v) ~= nil) then sub[k] = v end
    end
    return sub
end

function M.variant_hash(opt, extraTag)
    local sub = M.build_subset(opt)
    if next(sub) == nil and (not extraTag or extraTag == "") then return nil end
    local payload = json.encode(sub)
    if extraTag and extraTag ~= "" then payload = payload .. "|" .. tostring(extraTag) end
    return M.short_hash(payload)
end

local function arg_matches_removal(arg, pattern)
    arg, pattern = tostring(arg), tostring(pattern)
    if arg == pattern then return true end
    if pattern:sub(-1) == "*" then return arg:sub(1, #pattern - 1) == pattern:sub(1, -2) end
    if pattern:sub(-1) == "=" then return arg:sub(1, #pattern) == pattern end
    return arg:sub(1, #pattern + 1) == pattern .. "="
end

function M.apply_args(baseArgs, opt)
    opt = opt or {}
    local remove = opt.remove_args or {}
    local out = {}
    for _, a in ipairs(baseArgs or {}) do
        local drop = false
        for _, pat in ipairs(remove) do
            if arg_matches_removal(a, pat) then drop = true; break end
        end
        if not drop then out[#out + 1] = tostring(a) end
    end
    for _, a in ipairs(opt.args or {}) do out[#out + 1] = tostring(a) end
    return out
end

return M
