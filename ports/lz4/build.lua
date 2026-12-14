-- Zero-recompile meta umbrella for `ports/lz4`
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local cmDir = util.join(ctx.prefix, "lib", "cmake", "lz4")
        ctx.fs.mkdirs(cmDir)
        local lines = {
            "# Generated zero-recompile meta umbrella for ports/lz4",
            "get_property(_gcpkg_lz4_meta GLOBAL PROPERTY _GCPKG_LZ4_META_KEY)",
            'if(DEFINED _gcpkg_lz4_meta AND NOT "${_gcpkg_lz4_meta}" STREQUAL "' .. tostring(ctx.key or "") .. '")',
            '  message(FATAL_ERROR "gcpkg: conflicting lz4 meta slot keys")',
            "endif()",
            'set_property(GLOBAL PROPERTY _GCPKG_LZ4_META_KEY "' .. tostring(ctx.key or "") .. '")',
        }
        for _, e in ipairs({
            { id = "ports/lz4/headers", pkg = "lz4Headers" },
            { id = "ports/lz4/block",   pkg = "lz4_block" },
            { id = "ports/lz4/hc",      pkg = "lz4_hc" },
            { id = "ports/lz4/frame",   pkg = "lz4_frame" },
            { id = "ports/lz4/file",    pkg = "lz4_file" },
            { id = "ports/lz4/liblz4",  pkg = "lz4" },
        }) do
            local d = ctx.dep(e.id)
            if d and d.key then
                lines[#lines + 1] = string.format(
                    'find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)',
                    e.pkg, d.key, e.pkg
                )
            end
        end
        ctx.fs.write(util.join(cmDir, "lz4Config.cmake"), table.concat(lines, "\n") .. "\n")
        local lib = ctx.dep("ports/lz4/liblz4")
        local hdr = ctx.dep("ports/lz4/headers")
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
