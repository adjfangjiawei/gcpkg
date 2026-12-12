-- gcpkg.atomic -- reusable helpers for lean, version-resilient atomic ports.
-- Centralizes upstream version/SOVERSION detection, version-range checks,
-- dynamic source collection, transitive dependency flag aggregation, and
-- standard pkg-config / CMake package export generation so individual ports
-- never duplicate boilerplate.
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
-- Inspects optional custom patterns on specified files first, then falls back
-- to standard upstream metadata files (VERSION, libversion, CMakeLists.txt,
-- meson.build, configure.ac), and finally to `fallback`.
function M.detect_version(srcDir, fallback, opts)
    opts = opts or {}
    local ver, sover

    if opts.cmake_patterns or opts.sover_patterns then
        local cm = fs.read(util.join(srcDir, opts.cmake_file or "CMakeLists.txt")) or ""
        if opts.cmake_patterns then
            for _, pat in ipairs(opts.cmake_patterns) do
                local m = cm:match(pat)
                if m then ver = m; break end
            end
        end
        if opts.sover_patterns then
            for _, pat in ipairs(opts.sover_patterns) do
                local m = cm:match(pat)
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

    if not ver then
        local cm = fs.read(util.join(srcDir, "CMakeLists.txt"))
        if cm then
            local m = cm:match("project%s*%([^%)]-VERSION%s+([%d%.]+)")
                   or cm:match("CMAKE_PROJECT_VERSION%s+([%d%.]+)")
            if m then ver = m end
        end
    end

    if not ver then
        local mb = fs.read(util.join(srcDir, "meson.build"))
        if mb then
            local m = mb:match("version%s*:%s*'([%d%.]+)'")
                   or mb:match('version%s*:%s*"([%d%.]+)"')
            if m then ver = m end
        end
    end

    if not ver then
        local ac = fs.read(util.join(srcDir, "configure.ac"))
        if ac then
            local m = ac:match("AC_INIT%s*%([^,]+,%s*%[?([%d%.]+)%]?")
            if m then ver = m end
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

--- Compare semantic versions cleanly for version-specific upstream adaptations.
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

--- Dispatch version-specific build adaptations across multiple upstream series
-- (e.g., Qt 5 vs 6, FFmpeg 5/6/7, OpenSSL 1.1 vs 3.x, LLVM 18..23).
-- `rules` is an ordered list of `{ min = "x.y.z", max = "x.y.z", apply = fn_or_val }`.
-- Returns the first matching rule's value (or result of calling `apply(parsed)`).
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

--- Warn (or assert when opts.strict == true) if `version` falls outside
-- [min_ver, max_ver], helping maintainers catch breaking upstream bumps early.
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

--- Deterministically collect source/header files in `dir` matching any Lua
-- pattern in `include_pats` and excluding any pattern in `exclude_pats`.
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

--- Look up a resolved dependency manifest by port name from `ctx.all_dependencies` / `ctx.dependencies`.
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

--- Aggregate include dirs, lib dirs, libs, rpath flags, and link flags from
-- `ctx.all_dependencies` for atomic CLI / wrapper ports.
function M.collect_dep_flags(ctx, opts)
    opts = opts or {}
    local incs, libdirs, libs, lflags, rpaths = {}, {}, {}, {}, {}
    local libFilter = opts.lib_filter
    -- `ctx.all_dependencies` is bottom-up (leaves first, direct deps last).
    -- Unix static linkers require consumers BEFORE their dependencies, so reverse
    -- when emitting libraries and link flags.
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

--- Generate a standard pkg-config .pc file in `<prefix>/lib/pkgconfig/<name>.pc`.
function M.write_pkgconfig(opts)
    local pcdir = util.join(opts.prefix, "lib", "pkgconfig")
    fs.mkdirs(pcdir)
    local lines = {
        "prefix=" .. opts.prefix,
        "exec_prefix=${prefix}",
        "libdir=${exec_prefix}/lib",
        "includedir=${prefix}/include",
        "",
        "Name: " .. opts.name,
        "Description: " .. (opts.description or opts.name),
        "Version: " .. tostring(opts.version or "0.0.0"),
    }
    if opts.requires and #opts.requires > 0 then
        lines[#lines + 1] = "Requires: " .. table.concat(opts.requires, " ")
    end
    local libsPart = {}
    if opts.libs and #opts.libs > 0 then
        if not opts.no_self_libdir then
            libsPart[#libsPart + 1] = "-L${libdir}"
        end
        if opts.libdirs and #opts.libdirs > 0 then
            for _, d in ipairs(opts.libdirs) do libsPart[#libsPart + 1] = "-L" .. tostring(d) end
        end
        for _, l in ipairs(opts.libs) do
            local s = tostring(l)
            libsPart[#libsPart + 1] = s:sub(1, 1) == "-" and s or ("-l" .. s)
        end
    end
    lines[#lines + 1] = "Libs: " .. table.concat(libsPart, " ")
    if opts.libs_private and #opts.libs_private > 0 then
        lines[#lines + 1] = "Libs.private: " .. table.concat(opts.libs_private, " ")
    end
    local cflags = opts.cflags or "-I${includedir}"
    lines[#lines + 1] = "Cflags: " .. cflags
    fs.write(util.join(pcdir, (opts.pc_name or opts.name) .. ".pc"), table.concat(lines, "\n") .. "\n")
end

return M
