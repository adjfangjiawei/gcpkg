-- Thin zero-recompile umbrella for `ports/icu4c--unicode-org` (76.1 & 72.1).
-- Aggregates pre-built atomic L2 libraries (`stubdata`, `uc`, `i18n`, `io`, optional `layoutex`)
-- and exports standard `ICUConfig.cmake` (`ICU::data`, `ICU::uc`, `ICU::i18n`, `ICU::io`).
local util = require("gcpkg.util")
local common = load_local("_common.lua")

local function copy_lib_files(fs, srcLibDir, dstLibDir)
    if not fs.isdir(srcLibDir) then return end
    fs.mkdirs(dstLibDir)
    for _, name in ipairs(fs.listdir(srcLibDir) or {}) do
        local sp = util.join(srcLibDir, name)
        if fs.isfile(sp) and (name:match("%.a$") or name:match("%.so") or name:match("%.dylib") or name:match("%.lib$") or name:match("%.dll$")) then
            fs.copy(sp, util.join(dstLibDir, name))
        end
    end
end

return {
    build = function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local atomic = recipe.atomic
        local hdrDep = assert(ctx.dep("ports/icu4c--unicode-org/headers"), "missing icu4c/headers")
        local dataDep = assert(ctx.dep("ports/icu4c--unicode-org/stubdata"), "missing icu4c/stubdata")
        local ucDep = assert(ctx.dep("ports/icu4c--unicode-org/uc"), "missing icu4c/uc")
        local i18nDep = assert(ctx.dep("ports/icu4c--unicode-org/i18n"), "missing icu4c/i18n")
        local ioDep = assert(ctx.dep("ports/icu4c--unicode-org/io"), "missing icu4c/io")

        local libDir = util.join(ctx.prefix, "lib")
        local incDir = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")
        ctx.fs.mkdirs(libDir)

        for _, d in ipairs({ dataDep, ucDep, i18nDep, ioDep }) do
            copy_lib_files(ctx.fs, util.join(d.prefix, "lib"), libDir)
        end

        local dataLib = assert(atomic.find_dep_lib(dataDep, { "icudata" }), "missing icudata")
        local ucLib = assert(atomic.find_dep_lib(ucDep, { "icuuc" }), "missing icuuc")
        local i18nLib = assert(atomic.find_dep_lib(i18nDep, { "icui18n" }), "missing icui18n")
        local ioLib = assert(atomic.find_dep_lib(ioDep, { "icuio" }), "missing icuio")

        local function kind_of(p)
            return (p:match("%.a$") or p:match("%.lib$")) and "STATIC" or "SHARED"
        end
        local function imported(tgt, p, deps)
            local t = {
                "if(NOT TARGET " .. tgt .. ")",
                "  add_library(" .. tgt .. " " .. kind_of(p) .. " IMPORTED)",
                "  set_target_properties(" .. tgt .. " PROPERTIES",
                '    IMPORTED_LOCATION "' .. p .. '"',
                '    INTERFACE_INCLUDE_DIRECTORIES "' .. incDir .. '"',
            }
            if #deps > 0 then
                t[#t + 1] = '    INTERFACE_LINK_LIBRARIES "' .. table.concat(deps, ";") .. '"'
            end
            t[#t + 1] = "  )"
            t[#t + 1] = "endif()"
            return table.concat(t, "\n")
        end

        local ver = tostring(ctx.version or "76.1")
        local maj, min = ver:match("^(%d+)%.(%d+)")
        maj, min = maj or common.major_version(ver), min or "0"
        local cmakeDir = util.join(libDir, "cmake", "ICU")
        ctx.fs.mkdirs(cmakeDir)
        local body = {
            "# gcpkg atomic ICUConfig.cmake for ICU4C " .. ver,
            "set(ICU_FOUND TRUE)",
            'set(ICU_VERSION "' .. ver .. '")',
            'set(ICU_VERSION_STRING "' .. ver .. '")',
            'set(ICU_MAJOR_VERSION "' .. maj .. '")',
            'set(ICU_MINOR_VERSION "' .. min .. '")',
            'set(ICU_INCLUDE_DIR "' .. incDir .. '")',
            'set(ICU_INCLUDE_DIRS "' .. incDir .. '")',
            'set(ICU_DATA_LIBRARY "' .. dataLib .. '")',
            'set(ICU_UC_LIBRARY "' .. ucLib .. '")',
            'set(ICU_I18N_LIBRARY "' .. i18nLib .. '")',
            'set(ICU_IO_LIBRARY "' .. ioLib .. '")',
            'set(ICU_LIBRARIES "' .. i18nLib .. ";" .. ucLib .. ";" .. dataLib .. ";" .. ioLib .. '")',
            "foreach(_c ${ICU_FIND_COMPONENTS})",
            "  set(ICU_${_c}_FOUND TRUE)",
            '  string(TOUPPER "${_c}" _u)',
            "  set(ICU_${_u}_FOUND TRUE)",
            "endforeach()",
            "set(ICU_uc_FOUND TRUE)",
            "set(ICU_i18n_FOUND TRUE)",
            "set(ICU_data_FOUND TRUE)",
            "set(ICU_io_FOUND TRUE)",
            "set(ICU_UC_FOUND TRUE)",
            "set(ICU_I18N_FOUND TRUE)",
            "set(ICU_DATA_FOUND TRUE)",
            "set(ICU_IO_FOUND TRUE)",
            imported("ICU::data", dataLib, {}),
            imported("ICU::uc", ucLib, { "ICU::data" }),
            imported("ICU::i18n", i18nLib, { "ICU::uc", "ICU::data" }),
            imported("ICU::io", ioLib, { "ICU::i18n", "ICU::uc", "ICU::data" }),
        }
        ctx.fs.write(util.join(cmakeDir, "ICUConfig.cmake"), table.concat(body, "\n") .. "\n")
        ctx.fs.write(util.join(cmakeDir, "ICUConfigVersion.cmake"),
            'set(PACKAGE_VERSION "' .. ver .. '")\n' ..
            'if(PACKAGE_FIND_VERSION VERSION_LESS_EQUAL PACKAGE_VERSION)\n' ..
            '  set(PACKAGE_VERSION_COMPATIBLE TRUE)\n' ..
            '  if(PACKAGE_FIND_VERSION VERSION_EQUAL PACKAGE_VERSION)\n' ..
            '    set(PACKAGE_VERSION_EXACT TRUE)\n' ..
            '  endif()\n' ..
            'endif()\n')

        return {
            includes = { incDir },
            libdirs = { libDir },
            libs = { "icui18n", "icuuc", "icudata", "icuio" },
            cmake_dirs = { cmakeDir },
            pkgconfig_dirs = {
                util.join(ucDep.prefix, "lib", "pkgconfig"),
                util.join(i18nDep.prefix, "lib", "pkgconfig"),
                util.join(ioDep.prefix, "lib", "pkgconfig"),
            },
        }
    end,
}
