-- angelscript-scriptdictionary 2.37.0 -- atomic AngelScript add-on library (scriptdictionary).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "angelscript-scriptdictionary",
    version = "2.37.0",
    license = "Zlib",
    homepage = "https://www.angelcode.com/angelscript/",
    description = "AngelScript dictionary key-value map add-on library",
    source = {
        url = "https://www.angelcode.com/angelscript/sdk/files/angelscript_2.37.0.zip",
        strip = 1,
    },
    dependencies = { "angelscript", "angelscript-scriptarray" },
    pre_build = function(ctx)
        local as = assert(ctx.dep("angelscript"), "gcpkg: angelscript-scriptdictionary requires angelscript")
        local extraIncs = { as.prefix .. "/include" }
        local extraLibs = {}
        local d_angelscript_scriptarray = assert(ctx.dep("angelscript-scriptarray"), "missing angelscript-scriptarray")
        extraIncs[#extraIncs + 1] = d_angelscript_scriptarray.prefix .. "/include"
        extraLibs[#extraLibs + 1] = d_angelscript_scriptarray.prefix .. "/lib"

        local incStr = ""
        for _, p in ipairs(extraIncs) do
            incStr = incStr .. '  "$<BUILD_INTERFACE:' .. p .. '>"\n'
        end
        local cmake = [[
cmake_minimum_required(VERSION 3.16)
project(angelscript_scriptdictionary LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
file(GLOB ADDON_SRCS "add_on/scriptdictionary/*.cpp")
file(GLOB ADDON_HDRS "add_on/scriptdictionary/*.h")
add_library(angelscript_scriptdictionary ${ADDON_SRCS})
target_include_directories(angelscript_scriptdictionary PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/add_on/scriptdictionary>"
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/add_on>"
]] .. incStr .. [[  "$<INSTALL_INTERFACE:include>"
  "$<INSTALL_INTERFACE:include/angelscript/scriptdictionary>"
)
install(TARGETS angelscript_scriptdictionary ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES ${ADDON_HDRS} DESTINATION include/angelscript/scriptdictionary)
install(FILES ${ADDON_HDRS} DESTINATION include/scriptdictionary)
]]
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/angelscript/scriptdictionary", "@PREFIX@/include/scriptdictionary" },
        libdirs = { "@LIBDIR@" },
        libs = { "angelscript_scriptdictionary" },
        binaries = {},
    },
}
