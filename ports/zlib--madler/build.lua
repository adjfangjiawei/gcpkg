-- Zero-recompile meta umbrella for `ports/zlib--madler`
-- Forwards primary `libz` includes/libdirs/libs/pkgconfig_dirs so consumers referencing
-- `ports/zlib--madler` work seamlessly alongside fine-grained sub-atom consumers!
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local cmDir = util.join(ctx.prefix, "lib", "cmake", "ZLIB")
        ctx.fs.mkdirs(cmDir)
        local lines = {
            "# Generated zero-recompile meta umbrella for ports/zlib--madler",
            "get_property(_gcpkg_zlib_meta GLOBAL PROPERTY _GCPKG_ZLIB_META_KEY)",
            'if(DEFINED _gcpkg_zlib_meta AND NOT "${_gcpkg_zlib_meta}" STREQUAL "' .. tostring(ctx.key or "") .. '")',
            '  message(FATAL_ERROR "gcpkg: conflicting ZLIB meta slot keys")',
            "endif()",
            'set_property(GLOBAL PROPERTY _GCPKG_ZLIB_META_KEY "' .. tostring(ctx.key or "") .. '")',
        }
        for _, e in ipairs({
            { id = "ports/zlib--madler/headers", pkg = "ZLIBHeaders" },
            { id = "ports/zlib--madler/zutil",   pkg = "zlib_zutil" },
            { id = "ports/zlib--madler/adler32", pkg = "zlib_adler32" },
            { id = "ports/zlib--madler/crc32",   pkg = "zlib_crc32" },
            { id = "ports/zlib--madler/deflate", pkg = "zlib_deflate" },
            { id = "ports/zlib--madler/inflate", pkg = "zlib_inflate" },
            { id = "ports/zlib--madler/gzio",    pkg = "zlib_gzio" },
            { id = "ports/zlib--madler/libz",    pkg = "ZLIB" },
        }) do
            local d = ctx.dep(e.id)
            if d and d.key then
                lines[#lines + 1] = string.format(
                    'find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)',
                    e.pkg, d.key, e.pkg
                )
            end
        end
        ctx.fs.write(util.join(cmDir, "ZLIBConfig.cmake"), table.concat(lines, "\n") .. "\n")

        local libz = ctx.dep("ports/zlib--madler/libz")
        local hdr = ctx.dep("ports/zlib--madler/headers")
        local incs = {}
        if libz then for _, d in ipairs(libz.includes or {}) do incs[#incs + 1] = d end end
        if hdr then for _, d in ipairs(hdr.includes or {}) do incs[#incs + 1] = d end end
        return {
            meta = true,
            includes = util.uniq(incs),
            libdirs = libz and libz.libdirs or {},
            libs = libz and libz.libs or {},
            linkage = libz and libz.linkage or nil,
            cmake_dirs = { cmDir },
            pkgconfig_dirs = libz and libz.pkgconfig_dirs or {},
        }
    end,
}
