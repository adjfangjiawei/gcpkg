-- brotli-common 1.1.0 -- atomic Brotli brotlicommon library.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "brotli--google/common",
    version = "1.1.0",
    license = "MIT",
    homepage = "https://github.com/google/brotli",
    description = "Brotli atomic common dictionary and platform tables (zero deps)",
    source = {
        url = "https://codeload.github.com/google/brotli/tar.gz/refs/tags/v1.1.0",
        strip = 1,
    },
    dependencies = {  },
    pre_build = function(ctx)
        local extraInc, extraLink = "", ""
        local com = ctx.dep("brotli-common")
        if com then
            extraInc = '  "$<BUILD_INTERFACE:' .. com.prefix .. '/include>"\n'
            local ca = util.join(com.prefix, "lib", "libbrotlicommon.a")
            extraLink = 'target_link_libraries(brotlicommon PUBLIC "' .. (fs.isfile(ca) and ca or "-lbrotlicommon") .. '" m)\n'
        end
        local cmake = [[
cmake_minimum_required(VERSION 3.16)
project(brotlicommon VERSION 1.1.0 LANGUAGES C)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
file(GLOB SRCS "c/common/*.c")
add_library(brotlicommon ${SRCS})
target_include_directories(brotlicommon PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/c/include>"
]] .. extraInc .. [[  "$<INSTALL_INTERFACE:include>")
]] .. extraLink .. [[
install(TARGETS brotlicommon ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES c/include/brotli/types.h c/include/brotli/port.h c/include/brotli/shared_dictionary.h DESTINATION include/brotli)
]]
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "brotlicommon" },
        binaries = {},
    },
}
