-- Zero-recompile meta umbrella for `ports/zstd--facebook`
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local cmDir = util.join(ctx.prefix, "lib", "cmake", "zstd")
        ctx.fs.mkdirs(cmDir)
        local lines = {
            "# Generated zero-recompile meta umbrella for ports/zstd--facebook",
            "get_property(_gcpkg_zstd_meta GLOBAL PROPERTY _GCPKG_ZSTD_META_KEY)",
            'if(DEFINED _gcpkg_zstd_meta AND NOT "${_gcpkg_zstd_meta}" STREQUAL "' .. tostring(ctx.key or "") .. '")',
            '  message(FATAL_ERROR "gcpkg: conflicting zstd meta slot keys")',
            "endif()",
            'set_property(GLOBAL PROPERTY _GCPKG_ZSTD_META_KEY "' .. tostring(ctx.key or "") .. '")',
        }
        for _, e in ipairs({
            { id = "ports/zstd--facebook/headers",       pkg = "zstdHeaders" },
            { id = "ports/zstd--facebook/common",        pkg = "zstd_common" },
            { id = "ports/zstd--facebook/entropy",       pkg = "zstd_entropy" },
            { id = "ports/zstd--facebook/compress-fast", pkg = "zstd_compress_fast" },
            { id = "ports/zstd--facebook/compress-lazy", pkg = "zstd_compress_lazy" },
            { id = "ports/zstd--facebook/compress-opt",  pkg = "zstd_compress_opt" },
            { id = "ports/zstd--facebook/compress-core", pkg = "zstd_compress_core" },
            { id = "ports/zstd--facebook/compress-mt",   pkg = "zstd_compress_mt" },
            { id = "ports/zstd--facebook/decompress",    pkg = "zstd_decompress" },
            { id = "ports/zstd--facebook/dictbuilder",   pkg = "zstd_dictbuilder" },
            { id = "ports/zstd--facebook/legacy",        pkg = "zstd_legacy" },
            { id = "ports/zstd--facebook/libzstd",       pkg = "zstd" },
        }) do
            local d = ctx.dep(e.id)
            if d and d.key then
                lines[#lines + 1] = string.format(
                    'find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)',
                    e.pkg, d.key, e.pkg
                )
            end
        end
        ctx.fs.write(util.join(cmDir, "zstdConfig.cmake"), table.concat(lines, "\n") .. "\n")
        local lib = ctx.dep("ports/zstd--facebook/libzstd")
        local hdr = ctx.dep("ports/zstd--facebook/headers")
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
