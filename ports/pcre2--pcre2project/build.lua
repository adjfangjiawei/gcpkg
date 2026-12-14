-- Zero-recompile meta umbrella for `ports/pcre2--pcre2project`
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local cmDir = util.join(ctx.prefix, "lib", "cmake", "PCRE2")
        ctx.fs.mkdirs(cmDir)
        local lines = {
            "# Generated zero-recompile meta umbrella for ports/pcre2--pcre2project",
            "get_property(_gcpkg_pcre2_meta GLOBAL PROPERTY _GCPKG_PCRE2_META_KEY)",
            'if(DEFINED _gcpkg_pcre2_meta AND NOT "${_gcpkg_pcre2_meta}" STREQUAL "' .. tostring(ctx.key or "") .. '")',
            '  message(FATAL_ERROR "gcpkg: conflicting PCRE2 meta slot keys")',
            "endif()",
            'set_property(GLOBAL PROPERTY _GCPKG_PCRE2_META_KEY "' .. tostring(ctx.key or "") .. '")',
        }
        for _, e in ipairs({
            { id = "ports/pcre2--pcre2project/config",      pkg = "PCRE2Config" },
            { id = "ports/pcre2--pcre2project/pcre2-8",     pkg = "PCRE2_8" },
            { id = "ports/pcre2--pcre2project/pcre2-16",    pkg = "PCRE2_16" },
            { id = "ports/pcre2--pcre2project/pcre2-32",    pkg = "PCRE2_32" },
            { id = "ports/pcre2--pcre2project/pcre2-posix", pkg = "PCRE2_POSIX" },
        }) do
            local d = ctx.dep(e.id)
            if d and d.key then
                lines[#lines + 1] = string.format(
                    'find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)',
                    e.pkg, d.key, e.pkg
                )
            end
        end
        ctx.fs.write(util.join(cmDir, "PCRE2Config.cmake"), table.concat(lines, "\n") .. "\n")
        local p8 = ctx.dep("ports/pcre2--pcre2project/pcre2-8")
        local cfg = ctx.dep("ports/pcre2--pcre2project/config")
        local incs = {}
        if p8 then for _, d in ipairs(p8.includes or {}) do incs[#incs + 1] = d end end
        if cfg then for _, d in ipairs(cfg.includes or {}) do incs[#incs + 1] = d end end
        return {
            meta = true,
            includes = util.uniq(incs),
            libdirs = p8 and p8.libdirs or {},
            libs = p8 and p8.libs or {},
            defines = p8 and p8.defines or {},
            linkage = p8 and p8.linkage or nil,
            cmake_dirs = { cmDir },
            pkgconfig_dirs = p8 and p8.pkgconfig_dirs or {},
        }
    end,
}
