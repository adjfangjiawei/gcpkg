-- brotli-enc 1.1.0 -- atomic Brotli brotlienc library.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    pre_build = function(ctx)
        local extraInc, extraLink = "", ""
        local com = ctx.dep("brotli-common")
        if com then
            extraInc = '  "$<BUILD_INTERFACE:' .. com.prefix .. '/include>"\n'
            local ca = util.join(com.prefix, "lib", "libbrotlicommon.a")
            extraLink = 'target_link_libraries(brotlienc PUBLIC "' .. (fs.isfile(ca) and ca or "-lbrotlicommon") .. '" m)\n'
        end
        local cmake = [[
cmake_minimum_required(VERSION 3.16)
project(brotlienc VERSION 1.1.0 LANGUAGES C)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
file(GLOB SRCS "c/enc/*.c")
add_library(brotlienc ${SRCS})
target_include_directories(brotlienc PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/c/include>"
]] .. extraInc .. [[  "$<INSTALL_INTERFACE:include>")
]] .. extraLink .. [[
install(TARGETS brotlienc ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES c/include/brotli/encode.h DESTINATION include/brotli)
]]
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "brotlienc" },
        binaries = {},
    },
}
