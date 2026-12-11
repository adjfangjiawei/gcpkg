-- perfetto-sdk 49.0 -- Chromium/Android official Perfetto C++ tracing SDK.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "perfetto-sdk--google",
    version = "49.0",
    license = "Apache-2.0",
    homepage = "https://perfetto.dev",
    description = "Chromium/Android Perfetto high-performance C++ system & application tracing SDK",
    source = {
        url = "https://codeload.github.com/google/perfetto/tar.gz/refs/tags/v49.0",
        strip = 1,
        extract_paths = { "*/sdk/*" },
    },
    dependencies = {},
    pre_build = function(ctx)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), [[
cmake_minimum_required(VERSION 3.16)
project(perfetto_sdk VERSION 49.0 LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
add_library(perfetto sdk/perfetto.cc)
target_include_directories(perfetto PUBLIC "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/sdk>" "$<INSTALL_INTERFACE:include>")
target_link_libraries(perfetto PUBLIC pthread)
install(TARGETS perfetto ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES sdk/perfetto.h DESTINATION include)
]])
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "perfetto" }, link_flags = { "-lpthread" }, binaries = {} },
}
