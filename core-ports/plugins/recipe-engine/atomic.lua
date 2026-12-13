-- gcpkg.atomic -- pure microkernel helpers for version-resilient atomic ports.
--
-- Contains ZERO build-system or package-export format hardcoding.
-- Build-file version detection is dispatched to registered `build_rules`
-- plugins (`plugin.detect_version(srcDir)`), and ecosystem export helpers
-- are resolved dynamically from `channels` / `build_rules` plugins via __index.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

local M = {}

local function parse_semver(s)
    if not s then return nil end
    local clean = tostring(s):gsub("^%s+", ""):gsub("%s+$", ""):gsub("^[vV]", "")
    local maj, min, pat = clean:match("^(%d+)%.(%d+)%.(%d+)")
    if maj then
        return {
            version = maj .. "." .. min .. "." .. pat,
            major = tonumber(maj),
            minor = tonumber(min),
            patch = tonumber(pat),
            soversion = maj .. "." .. min,
        }
    end
    maj, min = clean:match("^(%d+)%.(%d+)")
    if maj then
        return {
            version = maj .. "." .. min .. ".0",
            major = tonumber(maj),
            minor = tonumber(min),
            patch = 0,
            soversion = maj .. "." .. min,
        }
    end
    return nil
end

local function cmp_semver(a, b)
    if a.major ~= b.major then return a.major < b.major and -1 or 1 end
    if a.minor ~= b.minor then return a.minor < b.minor and -1 or 1 end
    if a.patch ~= b.patch then return a.patch < b.patch and -1 or 1 end
    return 0
end

--- Detect upstream library version & SOVERSION dynamically from source tree.
function M.detect_version(srcDir, fallback, opts)
    opts = opts or {}
    local ver, sover

    local patFile = opts.file
    local verPats = opts.patterns
    if patFile and (verPats or opts.sover_patterns) then
        local txt = fs.read(util.join(srcDir, patFile)) or ""
        if verPats then
            for _, pat in ipairs(verPats) do
                local m = txt:match(pat)
                if m then ver = m; break end
            end
        end
        if opts.sover_patterns then
            for _, pat in ipairs(opts.sover_patterns) do
                local m = txt:match(pat)
                if m then sover = m; break end
            end
        end
    end

    if not ver then
        for _, fname in ipairs({ "VERSION", "VERSION.txt" }) do
            local txt = fs.read(util.join(srcDir, fname))
            if txt then
                local p = parse_semver(txt:match("([^\r\n]+)"))
                if p then ver = p.version; break end
            end
        end
    end

    -- Delegate build-file version detection to registered build-system plugins.
    if not ver then
        local okBr, buildRules = pcall(require, "gcpkg.build_rules")
        if okBr and buildRules and buildRules.ordered_plugins then
            for _, entry in ipairs(buildRules.ordered_plugins(opts.roots)) do
                local okMod, mod = pcall(buildRules.load, entry.name, { direct = true, roots = opts.roots })
                if okMod and type(mod) == "table" and type(mod.detect_version) == "function" then
                    local okV, v = pcall(mod.detect_version, srcDir)
                    if okV and type(v) == "string" and v ~= "" then
                        ver = v
                        break
                    end
                end
            end
        end
    end

    if not sover then
        local lv = fs.read(util.join(srcDir, "libversion"))
        if lv then
            local m = lv:match("([%d%.]+)")
            if m then sover = m end
        end
    end

    local parsed = parse_semver(ver) or parse_semver(fallback) or {
        version = tostring(fallback or "0.0.0"),
        major = 0, minor = 0, patch = 0,
        soversion = "0",
    }
    if sover then parsed.soversion = sover end
    return parsed
end

function M.version_ge(v, target)
    local a, b = parse_semver(v), parse_semver(target)
    if not a or not b then return false end
    return cmp_semver(a, b) >= 0
end

function M.version_lt(v, target)
    local a, b = parse_semver(v), parse_semver(target)
    if not a or not b then return false end
    return cmp_semver(a, b) < 0
end

function M.version_in_range(v, min_ver, max_ver)
    local cur = parse_semver(v)
    if not cur then return false end
    if min_ver then
        local lo = parse_semver(min_ver)
        if lo and cmp_semver(cur, lo) < 0 then return false end
    end
    if max_ver then
        local hi = parse_semver(max_ver)
        if hi and cmp_semver(cur, hi) > 0 then return false end
    end
    return true
end

function M.version_dispatch(version, rules, default_val)
    local cur = parse_semver(version)
    for _, r in ipairs(rules or {}) do
        if (not r.min and not r.max) or (cur and M.version_in_range(version, r.min, r.max)) then
            if type(r.apply) == "function" then
                return r.apply(cur)
            end
            return r.apply
        end
    end
    if type(default_val) == "function" then return default_val(cur) end
    return default_val
end

function M.check_version_range(port_name, version, min_ver, max_ver, opts)
    opts = opts or {}
    local cur = parse_semver(version)
    if not cur then return true end
    local lo = min_ver and parse_semver(min_ver) or nil
    local hi = max_ver and parse_semver(max_ver) or nil
    local ok = true
    if lo and cmp_semver(cur, lo) < 0 then ok = false end
    if hi and cmp_semver(cur, hi) > 0 then ok = false end
    if not ok then
        local msg = string.format(
            "gcpkg: %s: version %s is outside tested atomic recipe range [%s .. %s]",
            tostring(port_name), cur.version, tostring(min_ver or "*"), tostring(max_ver or "*")
        )
        if opts.strict then error(msg) end
        if gcpkg and gcpkg.log and gcpkg.log.warn then
            gcpkg.log.warn(msg)
        end
    end
    return ok
end

function M.collect_files(dir, include_pats, exclude_pats)
    local out = {}
    local entries = fs.listdir(dir) or {}
    table.sort(entries)
    for _, name in ipairs(entries) do
        local matched = false
        for _, pat in ipairs(include_pats or {}) do
            if name:match(pat) then matched = true; break end
        end
        if matched and exclude_pats then
            for _, pat in ipairs(exclude_pats) do
                if name:match(pat) then matched = false; break end
            end
        end
        if matched then
            out[#out + 1] = util.join(dir, name)
        end
    end
    return out
end

function M.find_dep(ctx, name)
    if type(ctx.dep) == "function" then
        local hit = ctx.dep(name)
        if hit then return hit end
    end
    for _, list in ipairs({ ctx.dependencies or {}, ctx.all_dependencies or {} }) do
        if type(list[name]) == "table" then return list[name] end
        for _, dep in ipairs(list) do
            if type(dep) == "table" and dep.name == name then
                return dep
            end
        end
    end
    return nil
end

function M.collect_dep_flags(ctx, opts)
    opts = opts or {}
    local incs, libdirs, libs, lflags, rpaths = {}, {}, {}, {}, {}
    local libFilter = opts.lib_filter
    local topDown = util.reverse(ctx.all_dependencies or {})
    for _, dep in ipairs(topDown) do
        for _, p in ipairs(dep.includes or {}) do incs[#incs + 1] = p end
        for _, p in ipairs(dep.libdirs or {}) do
            libdirs[#libdirs + 1] = p
            rpaths[#rpaths + 1] = "-Wl,-rpath," .. p
        end
        for _, l in ipairs(dep.libs or {}) do
            if not libFilter or libFilter(l, dep) then
                libs[#libs + 1] = l
            end
        end
        for _, f in ipairs(dep.link_flags or {}) do lflags[#lflags + 1] = f end
    end
    incs = util.uniq(incs)
    libdirs = util.uniq(libdirs)
    rpaths = util.uniq(rpaths)
    local flat = {}
    for _, d in ipairs(libdirs) do flat[#flat + 1] = "-L" .. d end
    if opts.rpath ~= false then
        for _, r in ipairs(rpaths) do flat[#flat + 1] = r end
    end
    for _, l in ipairs(libs) do
        local s = tostring(l)
        if s:sub(1, 1) == "-" or s:find("/", 1, true) or s:match("%.a$") or s:match("%.so") or s:match("%.dylib$") then
            flat[#flat + 1] = s
        else
            flat[#flat + 1] = "-l" .. s
        end
    end
    for _, f in ipairs(lflags) do flat[#flat + 1] = f end
    return {
        includes = incs,
        libdirs = libdirs,
        libs = libs,
        link_flags = lflags,
        rpath_flags = rpaths,
        flat_link_flags = flat,
    }
end

return setmetatable(M, {
    __index = function(_, key)
        if type(key) ~= "string" then return nil end
        local okCh, channels = pcall(require, "gcpkg.channels")
        if okCh and channels and type(channels.resolve_helper) == "function" then
            local fn = channels.resolve_helper(key)
            if fn then return fn end
        end
        local okBr, buildRules = pcall(require, "gcpkg.build_rules")
        if okBr and buildRules and type(buildRules.resolve_helper) == "function" then
            local fn = buildRules.resolve_helper(key)
            if fn then return fn end
        end
        return nil
    end,
})
