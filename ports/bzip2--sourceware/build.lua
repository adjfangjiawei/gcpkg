-- Zero-recompile meta umbrella for `ports/bzip2--sourceware`
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local cmDir = util.join(ctx.prefix, "lib", "cmake", "BZip2")
        ctx.fs.mkdirs(cmDir)
        local lines = {
            "# Generated zero-recompile meta umbrella for ports/bzip2--sourceware",
            "get_property(_gcpkg_bz2_meta GLOBAL PROPERTY _GCPKG_BZIP2_META_KEY)",
            'if(DEFINED _gcpkg_bz2_meta AND NOT "${_gcpkg_bz2_meta}" STREQUAL "' .. tostring(ctx.key or "") .. '")',
            '  message(FATAL_ERROR "gcpkg: conflicting BZip2 meta slot keys")',
            "endif()",
            'set_property(GLOBAL PROPERTY _GCPKG_BZIP2_META_KEY "' .. tostring(ctx.key or "") .. '")',
        }
        for _, e in ipairs({
            { id = "ports/bzip2--sourceware/headers",    pkg = "BZip2Headers" },
            { id = "ports/bzip2--sourceware/tables",     pkg = "bzip2_tables" },
            { id = "ports/bzip2--sourceware/huffman",    pkg = "bzip2_huffman" },
            { id = "ports/bzip2--sourceware/compress",   pkg = "bzip2_compress" },
            { id = "ports/bzip2--sourceware/decompress", pkg = "bzip2_decompress" },
            { id = "ports/bzip2--sourceware/bzlib",      pkg = "bzip2_bzlib" },
            { id = "ports/bzip2--sourceware/libbz2",     pkg = "BZip2" },
        }) do
            local d = ctx.dep(e.id)
            if d and d.key then
                lines[#lines + 1] = string.format(
                    'find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)',
                    e.pkg, d.key, e.pkg
                )
            end
        end
        ctx.fs.write(util.join(cmDir, "BZip2Config.cmake"), table.concat(lines, "\n") .. "\n")
        local lib = ctx.dep("ports/bzip2--sourceware/libbz2")
        local hdr = ctx.dep("ports/bzip2--sourceware/headers")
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
