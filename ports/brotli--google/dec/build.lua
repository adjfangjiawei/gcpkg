-- brotli-dec 1.1.0 -- atomic Brotli brotlidec library.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "brotli--google/dec",
    version = "1.1.0",
    license = "MIT",
    homepage = "https://github.com/google/brotli",
    description = "Brotli atomic decoder library ONLY (depends only on brotli-common — no encoder bloat)",
    source = {
        url = "https://codeload.github.com/google/brotli/tar.gz/refs/tags/v1.1.0",
        strip = 1,
    },
    dependencies = { "brotli--google/common" },
    pre_build = function(ctx)
        local extraInc, extraLink = "", ""
        local com = ctx.dep("brotli-common")
        if com then
            extraInc = '  "$<BUILD_INTERFACE:' .. com.prefix .. '/include>"\n'
            local ca = util.join(com.prefix, "lib", "libbrotlicommon.a")
            extraLink = 'target_link_libraries(brotlidec PUBLIC "' .. (fs.isfile(ca) and ca or "-lbrotlicommon") .. '" m)\n'
        end
        local cmake = [[
cmake_minimum_required(VERSION 3.16)
project(brotlidec VERSION 1.1.0 LANGUAGES C)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
file(GLOB SRCS "c/dec/*.c")
add_library(brotlidec ${SRCS})
target_include_directories(brotlidec PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/c/include>"
]] .. extraInc .. [[  "$<INSTALL_INTERFACE:include>")
]] .. extraLink .. [[
install(TARGETS brotlidec ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES c/include/brotli/decode.h DESTINATION include/brotli)
]]
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "brotlidec" },
        binaries = {},
    },
}
