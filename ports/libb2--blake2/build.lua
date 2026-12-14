-- Zero-recompile meta umbrella for `ports/libb2--blake2`
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local cmDir = util.join(ctx.prefix, "lib", "cmake", "libb2")
        ctx.fs.mkdirs(cmDir)
        local lines = {
            "# Generated zero-recompile meta umbrella for ports/libb2--blake2",
            "get_property(_gcpkg_libb2_meta GLOBAL PROPERTY _GCPKG_LIBB2_META_KEY)",
            'if(DEFINED _gcpkg_libb2_meta AND NOT "${_gcpkg_libb2_meta}" STREQUAL "' .. tostring(ctx.key or "") .. '")',
            '  message(FATAL_ERROR "gcpkg: conflicting libb2 meta slot keys")',
            "endif()",
            'set_property(GLOBAL PROPERTY _GCPKG_LIBB2_META_KEY "' .. tostring(ctx.key or "") .. '")',
        }
        local pkgMap = {
            { id = "ports/libb2--blake2/headers",  pkg = "libb2Headers" },
            { id = "ports/libb2--blake2/blake2s",  pkg = "blake2s" },
            { id = "ports/libb2--blake2/blake2b",  pkg = "blake2b" },
            { id = "ports/libb2--blake2/blake2sp", pkg = "blake2sp" },
            { id = "ports/libb2--blake2/blake2bp", pkg = "blake2bp" },
            { id = "ports/libb2--blake2/libb2",    pkg = "libb2" },
        }
        for _, e in ipairs(pkgMap) do
            local d = ctx.dep(e.id)
            if d and d.key then
                lines[#lines + 1] = string.format(
                    'find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)',
                    e.pkg, d.key, e.pkg
                )
            end
        end
        ctx.fs.write(util.join(cmDir, "libb2Config.cmake"), table.concat(lines, "\n") .. "\n")
        local lib = ctx.dep("ports/libb2--blake2/libb2")
        local hdr = ctx.dep("ports/libb2--blake2/headers")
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
