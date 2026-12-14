-- Zero-recompile meta umbrella for `ports/xz--tukaani-project`
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local cmDir = util.join(ctx.prefix, "lib", "cmake", "LibLZMA")
        ctx.fs.mkdirs(cmDir)
        local lines = {
            "# Generated zero-recompile meta umbrella for ports/xz--tukaani-project",
            "get_property(_gcpkg_xz_meta GLOBAL PROPERTY _GCPKG_LIBLZMA_META_KEY)",
            'if(DEFINED _gcpkg_xz_meta AND NOT "${_gcpkg_xz_meta}" STREQUAL "' .. tostring(ctx.key or "") .. '")',
            '  message(FATAL_ERROR "gcpkg: conflicting LibLZMA meta slot keys")',
            "endif()",
            'set_property(GLOBAL PROPERTY _GCPKG_LIBLZMA_META_KEY "' .. tostring(ctx.key or "") .. '")',
        }
        for _, e in ipairs({
            { id = "ports/xz--tukaani-project/config",  pkg = "LibLZMAConfig" },
            { id = "ports/xz--tukaani-project/liblzma", pkg = "LibLZMA" },
        }) do
            local d = ctx.dep(e.id)
            if d and d.key then
                lines[#lines + 1] = string.format(
                    'find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)',
                    e.pkg, d.key, e.pkg
                )
            end
        end
        ctx.fs.write(util.join(cmDir, "LibLZMAConfig.cmake"), table.concat(lines, "\n") .. "\n")
        local lib = ctx.dep("ports/xz--tukaani-project/liblzma")
        local cfg = ctx.dep("ports/xz--tukaani-project/config")
        local incs = {}
        if lib then for _, d in ipairs(lib.includes or {}) do incs[#incs + 1] = d end end
        if cfg then for _, d in ipairs(cfg.includes or {}) do incs[#incs + 1] = d end end
        return {
            meta = true,
            includes = util.uniq(incs),
            libdirs = lib and lib.libdirs or {},
            libs = lib and lib.libs or {},
            defines = lib and lib.defines or {},
            linkage = lib and lib.linkage or nil,
            cmake_dirs = { cmDir },
            pkgconfig_dirs = lib and lib.pkgconfig_dirs or {},
        }
    end,
}
