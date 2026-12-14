-- Zero-recompile meta umbrella for `ports/expat--libexpat`
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local cmDir = util.join(ctx.prefix, "lib", "cmake", "expat")
        ctx.fs.mkdirs(cmDir)
        local lines = {
            "# Generated zero-recompile meta umbrella for ports/expat--libexpat",
            "get_property(_gcpkg_expat_meta GLOBAL PROPERTY _GCPKG_EXPAT_META_KEY)",
            'if(DEFINED _gcpkg_expat_meta AND NOT "${_gcpkg_expat_meta}" STREQUAL "' .. tostring(ctx.key or "") .. '")',
            '  message(FATAL_ERROR "gcpkg: conflicting expat meta slot keys")',
            "endif()",
            'set_property(GLOBAL PROPERTY _GCPKG_EXPAT_META_KEY "' .. tostring(ctx.key or "") .. '")',
        }
        for _, e in ipairs({
            { id = "ports/expat--libexpat/config",   pkg = "expatConfig" },
            { id = "ports/expat--libexpat/xmltok",   pkg = "expat_xmltok" },
            { id = "ports/expat--libexpat/xmlrole",  pkg = "expat_xmlrole" },
            { id = "ports/expat--libexpat/xmlparse", pkg = "expat_xmlparse" },
            { id = "ports/expat--libexpat/libexpat", pkg = "expat" },
        }) do
            local d = ctx.dep(e.id)
            if d and d.key then
                lines[#lines + 1] = string.format(
                    'find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)',
                    e.pkg, d.key, e.pkg
                )
            end
        end
        ctx.fs.write(util.join(cmDir, "expatConfig.cmake"), table.concat(lines, "\n") .. "\n")
        local lib = ctx.dep("ports/expat--libexpat/libexpat")
        local cfg = ctx.dep("ports/expat--libexpat/config")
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
