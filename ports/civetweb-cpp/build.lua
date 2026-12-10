-- civetweb-cpp v1.16 -- atomic CivetWeb C++ wrapper library (CivetServer, links civetweb-c).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "civetweb-cpp",
    version = "v1.16",
    license = "MIT",
    homepage = "https://github.com/civetweb/civetweb",
    description = "Atomic CivetWeb C++ wrapper library (CivetServer.h, links civetweb-c)",
    source = {
        url = "https://codeload.github.com/civetweb/civetweb/tar.gz/refs/tags/v1.16",
        strip = 1,
    },
    dependencies = { "civetweb-c" },
    pre_build = function(ctx)
        local c = assert(ctx.dep("civetweb-c"), "missing civetweb-c")
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(civetweb_cpp LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
option(BUILD_SHARED_LIBS "Build shared libcivetweb-cpp" OFF)
add_library(civetweb-cpp src/CivetServer.cpp)
target_include_directories(civetweb-cpp PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>"
  "$<BUILD_INTERFACE:%s/include>"
  "$<INSTALL_INTERFACE:include>"
)
install(TARGETS civetweb-cpp ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES include/CivetServer.h DESTINATION include)
]], c.prefix)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "civetweb-cpp" },
        binaries = {},
    },
}
