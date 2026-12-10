-- angelscript-scriptbuilder 2.37.0 -- atomic AngelScript add-on library (scriptbuilder).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "angelscript-scriptbuilder",
    version = "2.37.0",
    license = "Zlib",
    homepage = "https://www.angelcode.com/angelscript/",
    description = "AngelScript CScriptBuilder add-on (#include preprocessor & metadata)",
    source = {
        url = "https://www.angelcode.com/angelscript/sdk/files/angelscript_2.37.0.zip",
        strip = 1,
    },
    dependencies = { "angelscript" },
    pre_build = function(ctx)
        local as = assert(ctx.dep("angelscript"), "gcpkg: angelscript-scriptbuilder requires angelscript")
        local extraIncs = { as.prefix .. "/include" }
        local extraLibs = {}

        local incStr = ""
        for _, p in ipairs(extraIncs) do
            incStr = incStr .. '  "$<BUILD_INTERFACE:' .. p .. '>"\n'
        end
        local cmake = [[
cmake_minimum_required(VERSION 3.16)
project(angelscript_scriptbuilder LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
file(GLOB ADDON_SRCS "add_on/scriptbuilder/*.cpp")
file(GLOB ADDON_HDRS "add_on/scriptbuilder/*.h")
add_library(angelscript_scriptbuilder ${ADDON_SRCS})
target_include_directories(angelscript_scriptbuilder PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/add_on/scriptbuilder>"
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/add_on>"
]] .. incStr .. [[  "$<INSTALL_INTERFACE:include>"
  "$<INSTALL_INTERFACE:include/angelscript/scriptbuilder>"
)
install(TARGETS angelscript_scriptbuilder ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES ${ADDON_HDRS} DESTINATION include/angelscript/scriptbuilder)
install(FILES ${ADDON_HDRS} DESTINATION include/scriptbuilder)
]]
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/angelscript/scriptbuilder", "@PREFIX@/include/scriptbuilder" },
        libdirs = { "@LIBDIR@" },
        libs = { "angelscript_scriptbuilder" },
        binaries = {},
    },
}
