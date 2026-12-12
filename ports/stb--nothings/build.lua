-- Zero-rebuild umbrella for stb--nothings (composes atomic stb--nothings/* components + unified stbConfig.cmake/stb.pc).
local recipe = require("gcpkg.recipe")
local atomic = require("gcpkg.atomic")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.meta {
    build = function(ctx)
        local incDirs, libDirs, libs = {}, {}, {}
        local pcReqs = {}
        local cmakeIncludes = {}
        for _, d in ipairs(ctx.all_dependencies or {}) do
            if d.includes then for _, p in ipairs(d.includes) do incDirs[#incDirs + 1] = p end end
            if d.libdirs then for _, p in ipairs(d.libdirs) do libDirs[#libDirs + 1] = p end end
            if d.libs then for _, l in ipairs(d.libs) do libs[#libs + 1] = l end end
            if d.name and d.name:sub(1, 14) == "stb--nothings/" and d.prefix then
                local mod = d.name:sub(15)
                local pc = "stb-" .. mod
                local cm = "stb_" .. mod:gsub("-", "_")
                pcReqs[#pcReqs + 1] = pc
                local dk = util.basename(d.prefix)
                local absCfg = util.join(d.prefix, "lib", "cmake", cm):gsub("\\", "/")
                cmakeIncludes[#cmakeIncludes + 1] = string.format(
                    '  find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" "%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)',
                    cm, dk, cm, absCfg)
            end
        end

        local libDir = util.join(ctx.prefix, "lib")
        local cmakeDir = util.join(libDir, "cmake", "stb")
        fs.mkdirs(cmakeDir)

        atomic.write_pkgconfig({
            prefix = ctx.prefix,
            name = "stb",
            description = ctx.description or "Modular stb umbrella bundle",
            version = "1.0.0",
            requires = pcReqs,
        })

        local targets = {}
        for _, d in ipairs(ctx.all_dependencies or {}) do
            if d.name and d.name:sub(1, 14) == "stb--nothings/" then
                targets[#targets + 1] = "stb::" .. d.name:sub(15):gsub("-", "_")
            end
        end
        fs.write(util.join(cmakeDir, "stbConfig.cmake"), string.format([[
get_property(_gcpkg_loaded GLOBAL PROPERTY _GCPKG_STB_UMBRELLA_LOADED)
if(NOT _gcpkg_loaded)
  set_property(GLOBAL PROPERTY _GCPKG_STB_UMBRELLA_LOADED TRUE)
%s
  if(NOT TARGET stb::stb)
    add_library(stb::stb INTERFACE IMPORTED)
    set_target_properties(stb::stb PROPERTIES
      INTERFACE_LINK_LIBRARIES "%s"
    )
  endif()
endif()
]], table.concat(cmakeIncludes, "\n"), table.concat(targets, ";")))

        fs.write(util.join(cmakeDir, "stbConfigVersion.cmake"), [[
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
            libdirs = util.uniq(libDirs),
            libs = util.uniq(libs),
            defines = ctx.defines or {},
            link_flags = ctx.link_flags or {},
            binaries = {},
            compdb_files = {},
        }
    end,
}
