-- catch2-main 3.7.1 -- atomic Catch2 default main() driver library (links catch2-core).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "catch2-main",
    version = "3.7.1",
    license = "BSL-1.0",
    homepage = "https://github.com/catchorg/Catch2",
    description = "Atomic Catch2 v3 default main() entry library (libCatch2Main, links catch2-core)",
    source = {
        url = "https://codeload.github.com/catchorg/Catch2/tar.gz/refs/tags/v3.7.1",
        strip = 1,
    },
    dependencies = { "catch2-core" },
    pre_build = function(ctx)
        local core = assert(ctx.dep("catch2-core"), "missing catch2-core")
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(Catch2Main LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
option(BUILD_SHARED_LIBS "Build shared libCatch2Main" OFF)
add_library(Catch2Main src/catch2/internal/catch_main.cpp)
target_include_directories(Catch2Main PRIVATE "%s/include" "${CMAKE_CURRENT_SOURCE_DIR}/src")
install(TARGETS Catch2Main ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
]], core.prefix)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = {},
        libdirs = { "@LIBDIR@" },
        libs = { "Catch2Main" },
        binaries = {},
    },
}
