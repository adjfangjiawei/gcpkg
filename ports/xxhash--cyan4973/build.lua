-- Zero-recompile meta umbrella for `ports/xxhash--cyan4973`
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local deps = {}
        for _, id in ipairs({
            "ports/xxhash--cyan4973/headers",
            "ports/xxhash--cyan4973/xxh32",
            "ports/xxhash--cyan4973/xxh64",
            "ports/xxhash--cyan4973/xxh3",
            "ports/xxhash--cyan4973/x86dispatch",
            "ports/xxhash--cyan4973/libxxhash",
        }) do
            local d = ctx.dep(id)
            if d and d.key then deps[#deps + 1] = d end
        end
        local cmDir = util.join(ctx.prefix, "lib", "cmake", "xxHash")
        ctx.fs.mkdirs(cmDir)
        local lines = {
            "# Generated zero-recompile meta umbrella for ports/xxhash--cyan4973",
            "get_property(_gcpkg_xxhash_meta GLOBAL PROPERTY _GCPKG_XXHASH_META_KEY)",
            'if(DEFINED _gcpkg_xxhash_meta AND NOT "${_gcpkg_xxhash_meta}" STREQUAL "' .. tostring(ctx.key or "") .. '")',
            '  message(FATAL_ERROR "gcpkg: conflicting xxHash meta slot keys")',
            "endif()",
            'set_property(GLOBAL PROPERTY _GCPKG_XXHASH_META_KEY "' .. tostring(ctx.key or "") .. '")',
        }
        local pkgMap = {
            ["ports/xxhash--cyan4973/headers"] = "xxHashHeaders",
            ["ports/xxhash--cyan4973/xxh32"] = "xxh32",
            ["ports/xxhash--cyan4973/xxh64"] = "xxh64",
            ["ports/xxhash--cyan4973/xxh3"] = "xxh3",
            ["ports/xxhash--cyan4973/x86dispatch"] = "xxh_x86dispatch",
            ["ports/xxhash--cyan4973/libxxhash"] = "xxHash",
        }
        for _, d in ipairs(deps) do
            local pkg = pkgMap[d.name]
            if pkg then
                lines[#lines + 1] = string.format(
                    'find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)',
                    pkg, d.key, pkg
                )
            end
        end
        ctx.fs.write(util.join(cmDir, "xxHashConfig.cmake"), table.concat(lines, "\n") .. "\n")
        local lib = ctx.dep("ports/xxhash--cyan4973/libxxhash")
        local hdr = ctx.dep("ports/xxhash--cyan4973/headers")
        local incs = {}
        if lib then for _, d in ipairs(lib.includes or {}) do incs[#incs + 1] = d end end
        if hdr then for _, d in ipairs(hdr.includes or {}) do incs[#incs + 1] = d end end
        return {
            meta = true,
            includes = util.uniq(incs),
            libdirs = lib and lib.libdirs or {},
            libs = lib and lib.libs or {},
            linkage = lib and lib.linkage or nil,
            cmake_dirs = { cmDir },
            pkgconfig_dirs = lib and lib.pkgconfig_dirs or {},
        }
    end,
}
