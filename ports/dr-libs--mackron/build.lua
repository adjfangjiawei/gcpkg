-- Zero-rebuild umbrella for dr-libs--mackron (composes wav/mp3/flac + unified dr_libsConfig.cmake/dr-libs.pc).
local recipe = require("gcpkg.recipe")
local atomic = require("gcpkg.atomic")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.meta {
    build = function(ctx)
        local incDirs, pcReqs, cmakeIncludes, targets = {}, {}, {}, {}
        for _, d in ipairs(ctx.all_dependencies or {}) do
            if d.includes then for _, p in ipairs(d.includes) do incDirs[#incDirs + 1] = p end end
            if d.name and d.name:sub(1, 17) == "dr-libs--mackron/" and d.prefix then
                local mod = d.name:sub(18)
                local pc = "dr-" .. mod
                local cm = "dr_" .. mod
                pcReqs[#pcReqs + 1] = pc
                targets[#targets + 1] = "dr_libs::" .. mod
                local dk = util.basename(d.prefix)
                local absCfg = util.join(d.prefix, "lib", "cmake", cm):gsub("\\", "/")
                cmakeIncludes[#cmakeIncludes + 1] = string.format(
                    '  find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)',
                    cm, dk, cm, absCfg)
            end
        end

        local cmakeDir = util.join(ctx.prefix, "lib", "cmake", "dr_libs")
        fs.mkdirs(cmakeDir)

        atomic.write_pkgconfig({
            prefix = ctx.prefix,
            name = "dr-libs",
            description = ctx.description or "Modular dr_libs umbrella bundle",
            version = "1.0.0",
            requires = pcReqs,
        })

        fs.write(util.join(cmakeDir, "dr_libsConfig.cmake"), string.format([[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_DR_LIBS_UMBRELLA_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_DR_LIBS_UMBRELLA_LOADED TRUE)
%s
  if(NOT TARGET dr_libs::dr_libs)
    add_library(dr_libs::dr_libs INTERFACE IMPORTED)
    set_target_properties(dr_libs::dr_libs PROPERTIES
      INTERFACE_LINK_LIBRARIES "%s"
    )
  endif()
endif()
]], table.concat(cmakeIncludes, "\n"), table.concat(targets, ";")))

        fs.write(util.join(cmakeDir, "dr_libsConfigVersion.cmake"), [[
set(PACKAGE_VERSION "1.0.0")
if(PACKAGE_VERSION VERSION_LESS PACKAGE_FIND_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
  if(PACKAGE_FIND_VERSION STREQUAL PACKAGE_VERSION)
    set(PACKAGE_VERSION_EXACT TRUE)
  endif()
endif()
]])

        return {
            meta = true,
            includes = util.uniq(incDirs),
            libdirs = {},
            libs = {},
            defines = ctx.defines or {},
            link_flags = ctx.link_flags or {},
            binaries = {},
            compdb_files = {},
        }
    end,
}
