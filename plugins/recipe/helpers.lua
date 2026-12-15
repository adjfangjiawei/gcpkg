-- Scoped Port Build Helpers (`plugins/recipe/helpers.lua`)
-- Pure plugin-side helpers replacing legacy `gcpkg.port_helpers` & `gcpkg.triplet`.
-- All filesystem access goes strictly through `ctx.fs` / `scope:fs()` and all
-- dependency lookups stay strictly within the port's `VisibilityClosure`.
local util = require("gcpkg.util")
local version = require("gcpkg.version")

return function(scope)
    local fs = scope:fs()
    local H = {}

    local function dep_list(ctx)
        if type(ctx) ~= "table" then return {} end
        if type(ctx.deps) == "function" then return ctx.deps() or {} end
        return ctx.all_dependencies or ctx.dependencies or {}
    end

    local function find_dep(ctx, name)
        if type(ctx) ~= "table" or not name then return nil end
        if type(ctx.dep) == "function" then
            local ok, d = pcall(ctx.dep, name)
            if ok and type(d) == "table" then return d end
        end
        local want = tostring(name)
        for _, m in ipairs(dep_list(ctx)) do
            if type(m) == "table" and (m.name == want or m.rel_id == want or m.port_id == want
               or (type(m.name) == "string" and m.name:sub(-#want) == want)) then
                return m
            end
        end
        return nil
    end

    function H.dep_prefix(ctx, name)
        local d = find_dep(ctx, name)
        return d and d.prefix or nil
    end

    function H.dep_include(ctx, name)
        local d = find_dep(ctx, name)
        if not d then return nil end
        if type(d.includes) == "table" and d.includes[1] then return d.includes[1] end
        return d.prefix and util.join(d.prefix, "include") or nil
    end

    function H.dep_include_dirs(ctx, names)
        local out = {}
        local list = type(names) == "table" and names or nil
        if list then
            for _, n in ipairs(list) do
                local inc = H.dep_include(ctx, n)
                if inc then out[#out + 1] = inc end
            end
        else
            for _, d in ipairs(dep_list(ctx)) do
                if type(d) == "table" then
                    for _, inc in ipairs(d.includes or {}) do out[#out + 1] = inc end
                end
            end
        end
        return util.uniq(out)
    end

    function H.dep_include_flags(ctx, names)
        local out = {}
        for _, inc in ipairs(H.dep_include_dirs(ctx, names)) do
            out[#out + 1] = "-I" .. inc
        end
        return out
    end

    function H.all_prefixes(ctx)
        local out = {}
        for _, d in ipairs(dep_list(ctx)) do
            if type(d) == "table" and d.prefix then out[#out + 1] = d.prefix end
        end
        return util.uniq(out)
    end

    function H.cmake_prefix(ctx, names)
        local out = {}
        if type(names) == "table" then
            for _, n in ipairs(names) do
                local p = H.dep_prefix(ctx, n)
                if p then out[#out + 1] = p end
            end
        else
            out = H.all_prefixes(ctx)
        end
        return table.concat(util.uniq(out), ";")
    end

    function H.all_cmake_prefix(ctx)
        return table.concat(H.all_prefixes(ctx), ";")
    end

    function H.direct_path_list(ctx, field)
        local out = {}
        field = field or "prefix"
        for _, d in ipairs(dep_list(ctx)) do
            if type(d) == "table" then
                local v = d[field]
                if type(v) == "string" and v ~= "" then
                    out[#out + 1] = v
                elseif type(v) == "table" then
                    for _, item in ipairs(v) do out[#out + 1] = tostring(item) end
                end
            end
        end
        return util.uniq(out)
    end

    function H.flags(ctx, names)
        local cflags, ldflags = {}, {}
        local deps = {}
        if type(names) == "table" then
            for _, n in ipairs(names) do
                local d = find_dep(ctx, n)
                if d then deps[#deps + 1] = d end
            end
        else
            deps = dep_list(ctx)
        end
        for _, d in ipairs(deps) do
            if type(d) == "table" then
                for _, inc in ipairs(d.includes or {}) do cflags[#cflags + 1] = "-I" .. inc end
                for _, ld in ipairs(d.libdirs or {}) do ldflags[#ldflags + 1] = "-L" .. ld end
            end
        end
        return table.concat(util.uniq(cflags), " "), table.concat(util.uniq(ldflags), " ")
    end

    function H.lib_file(ctx, depName, libStem)
        local cfs = (type(ctx) == "table" and ctx.fs) or fs
        local d = find_dep(ctx, depName)
        if not d then return nil end
        local dirs = (type(d.libdirs) == "table" and #d.libdirs > 0) and d.libdirs
                     or (d.prefix and { util.join(d.prefix, "lib"), util.join(d.prefix, "lib64") } or {})
        local exts = { ".a", ".so", ".dylib", ".lib" }
        for _, dir in ipairs(dirs) do
            for _, ext in ipairs(exts) do
                local cand = util.join(dir, "lib" .. libStem .. ext)
                if cfs.isfile(cand) then return cand end
                local cand2 = util.join(dir, libStem .. ext)
                if cfs.isfile(cand2) then return cand2 end
            end
        end
        return nil
    end

    function H.license(ctx, files, subDir)
        local cfs = (type(ctx) == "table" and ctx.fs) or fs
        local srcDir = (type(ctx) == "table" and (ctx.src or ctx.src_dir)) or "."
        local pkgSlug = subDir or tostring((ctx and (ctx.rel_id or ctx.name or "pkg")) or "pkg"):gsub("/", "-")
        local dstDir = util.join(ctx.prefix, "share", "doc", pkgSlug)
        cfs.mkdirs(dstDir)
        local list = type(files) == "table" and files or { "LICENSE", "LICENSE.txt", "LICENSE.md", "COPYING", "COPYING.txt", "COPYRIGHT" }
        for _, rel in ipairs(list) do
            local p = util.isabs(rel) and rel or util.join(srcDir, rel)
            if cfs.isfile(p) then
                cfs.copy(p, util.join(dstDir, util.basename(p)))
            end
        end
    end

    function H.restrict_pkgconfig(ctx, names)
        local cfs = (type(ctx) == "table" and ctx.fs) or fs
        local dirs = {}
        local deps = {}
        if type(names) == "table" then
            for _, n in ipairs(names) do
                local d = find_dep(ctx, n)
                if d then deps[#deps + 1] = d end
            end
        else
            deps = dep_list(ctx)
        end
        for _, d in ipairs(deps) do
            if type(d) == "table" then
                if type(d.pkgconfig_dirs) == "table" then
                    for _, pd in ipairs(d.pkgconfig_dirs) do dirs[#dirs + 1] = pd end
                elseif d.prefix then
                    for _, sub in ipairs({ "lib/pkgconfig", "lib64/pkgconfig", "share/pkgconfig" }) do
                        local cand = util.join(d.prefix, sub)
                        if cfs.isdir(cand) then dirs[#dirs + 1] = cand end
                    end
                end
            end
        end
        local sep = util.path_sep()
        return table.concat(util.uniq(dirs), sep)
    end

    -- Pure profile-facts helpers replacing legacy `gcpkg.triplet`
    function H.facts(ctx)
        return (type(ctx) == "table" and (ctx.target_facts or ctx.target_profile)) or {}
    end

    function H.scalar(ctx, key, defaultVal)
        local f = H.facts(ctx)
        local v = f[key]
        if v == nil then return defaultVal end
        return v
    end

    function H.kernel_at_least(ctx, minVer)
        local f = H.facts(ctx)
        local cur = f.kernel_version or f.os_version
        if not cur or cur == "" then return true end
        return version.compare(tostring(cur), tostring(minVer)) >= 0
    end

    function H.autotools_args(ctx)
        local f = H.facts(ctx)
        local args = {}
        if f.triplet and f.triplet ~= "" then
            args[#args + 1] = "--host=" .. tostring(f.triplet)
        end
        return args
    end

    function H.lua(ctx, expr)
        local f = H.facts(ctx)
        if type(expr) == "function" then return expr(f) end
        return f[expr]
    end

    return H
end
