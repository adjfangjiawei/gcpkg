-- angelscript-scriptmath 2.37.0 -- atomic AngelScript add-on library (scriptmath).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "angelscript-scriptmath",
    version = "2.37.0",
    license = "Zlib",
    homepage = "https://www.angelcode.com/angelscript/",
    description = "AngelScript math & complex number add-on library",
    source = {
        url = "https://www.angelcode.com/angelscript/sdk/files/angelscript_2.37.0.zip",
        strip = 1,
    },
    dependencies = { "angelscript" },
    pre_build = function(ctx)
        local as = assert(ctx.dep("angelscript"), "gcpkg: angelscript-scriptmath requires angelscript")
        local extraIncs = { as.prefix .. "/include" }
        local extraLibs = {}

        local incStr = ""
        for _, p in ipairs(extraIncs) do
            incStr = incStr .. '  "$<BUILD_INTERFACE:' .. p .. '>"\n'
        end
        local cmake = [[
cmake_minimum_required(VERSION 3.16)
project(angelscript_scriptmath LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
file(GLOB ADDON_SRCS "add_on/scriptmath/*.cpp")
file(GLOB ADDON_HDRS "add_on/scriptmath/*.h")
add_library(angelscript_scriptmath ${ADDON_SRCS})
target_include_directories(angelscript_scriptmath PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/add_on/scriptmath>"
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/add_on>"
]] .. incStr .. [[  "$<INSTALL_INTERFACE:include>"
  "$<INSTALL_INTERFACE:include/angelscript/scriptmath>"
)
install(TARGETS angelscript_scriptmath ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES ${ADDON_HDRS} DESTINATION include/angelscript/scriptmath)
install(FILES ${ADDON_HDRS} DESTINATION include/scriptmath)
]]
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/angelscript/scriptmath", "@PREFIX@/include/scriptmath" },
        libdirs = { "@LIBDIR@" },
        libs = { "angelscript_scriptmath" },
        binaries = {},
    },
}
