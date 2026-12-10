-- angelscript-scriptstdstring 2.37.0 -- atomic AngelScript add-on library (scriptstdstring).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "angelscript-scriptstdstring",
    version = "2.37.0",
    license = "Zlib",
    homepage = "https://www.angelcode.com/angelscript/",
    description = "AngelScript std::string add-on library (string type & utilities)",
    source = {
        url = "https://www.angelcode.com/angelscript/sdk/files/angelscript_2.37.0.zip",
        strip = 1,
    },
    dependencies = { "angelscript" },
    pre_build = function(ctx)
        local as = assert(ctx.dep("angelscript"), "gcpkg: angelscript-scriptstdstring requires angelscript")
        local extraIncs = { as.prefix .. "/include" }
        local extraLibs = {}

        local incStr = ""
        for _, p in ipairs(extraIncs) do
            incStr = incStr .. '  "$<BUILD_INTERFACE:' .. p .. '>"\n'
        end
        local cmake = [[
cmake_minimum_required(VERSION 3.16)
project(angelscript_scriptstdstring LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
file(GLOB ADDON_SRCS "add_on/scriptstdstring/*.cpp")
file(GLOB ADDON_HDRS "add_on/scriptstdstring/*.h")
add_library(angelscript_scriptstdstring ${ADDON_SRCS})
target_include_directories(angelscript_scriptstdstring PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/add_on/scriptstdstring>"
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/add_on>"
]] .. incStr .. [[  "$<INSTALL_INTERFACE:include>"
  "$<INSTALL_INTERFACE:include/angelscript/scriptstdstring>"
)
install(TARGETS angelscript_scriptstdstring ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES ${ADDON_HDRS} DESTINATION include/angelscript/scriptstdstring)
install(FILES ${ADDON_HDRS} DESTINATION include/scriptstdstring)
]]
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/angelscript/scriptstdstring", "@PREFIX@/include/scriptstdstring" },
        libdirs = { "@LIBDIR@" },
        libs = { "angelscript_scriptstdstring" },
        binaries = {},
    },
}
