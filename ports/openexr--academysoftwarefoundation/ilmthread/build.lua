-- openexr-ilmthread 3.3.2 -- atomic OpenEXR IlmThread task/threadpool library.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "openexr--academysoftwarefoundation/ilmthread",
    version = "3.3.2",
    license = "BSD-3-Clause",
    homepage = "https://openexr.com",
    description = "Atomic OpenEXR IlmThread thread-pool and synchronization library (depends only on openexr-iex)",
    source = {
        url = "https://codeload.github.com/AcademySoftwareFoundation/openexr/tar.gz/refs/tags/v3.3.2",
        strip = 1,
        extract_paths = { "*/src/lib/IlmThread/*" },
    },
    dependencies = { "openexr--academysoftwarefoundation/iex" },
    pre_build = function(ctx)
        local iex = assert(ctx.dep("openexr--academysoftwarefoundation/iex"), "gcpkg: openexr-ilmthread requires openexr-iex")
        local ver = ctx.version or "3.3.2"
        local maj, min, pat = ver:match("^(%d+)%.(%d+)%.(%d+)")
        maj, min, pat = maj or "3", min or "3", pat or "2"
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(IlmThread VERSION %s.%s.%s LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
option(ILMTHREAD_ENABLE_THREADING "Enable POSIX/std threading" ON)
file(MAKE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR")
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR/IlmThreadConfig.h"
"#pragma once\n#define ILMTHREAD_THREADING_ENABLED 1\n#define ILMTHREAD_HAVE_POSIX_SEMAPHORES 1\n#define ILMTHREAD_INTERNAL_NAMESPACE IlmThread_%s_%s\n#define ILMTHREAD_NAMESPACE IlmThread\n#define ILMTHREAD_INTERNAL_NAMESPACE_HEADER_ENTER namespace ILMTHREAD_INTERNAL_NAMESPACE {\n#define ILMTHREAD_INTERNAL_NAMESPACE_HEADER_EXIT }\n#define ILMTHREAD_INTERNAL_NAMESPACE_SOURCE_ENTER namespace ILMTHREAD_INTERNAL_NAMESPACE {\n#define ILMTHREAD_INTERNAL_NAMESPACE_SOURCE_EXIT }\n")
file(GLOB ILM_SRCS "src/lib/IlmThread/*.cpp")
list(FILTER ILM_SRCS EXCLUDE REGEX "Win32\.cpp$")
file(GLOB ILM_HDRS "src/lib/IlmThread/*.h")
add_library(IlmThread ${ILM_SRCS})
target_compile_definitions(IlmThread PRIVATE ILMTHREAD_EXPORTS)
target_include_directories(IlmThread PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR>"
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src/lib/IlmThread>"
  "$<BUILD_INTERFACE:%s/include>"
  "$<BUILD_INTERFACE:%s/include/OpenEXR>"
  "$<INSTALL_INTERFACE:include>"
  "$<INSTALL_INTERFACE:include/OpenEXR>")
target_link_libraries(IlmThread PUBLIC pthread)
install(TARGETS IlmThread ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES ${ILM_HDRS} "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR/IlmThreadConfig.h" DESTINATION include/OpenEXR)
]], maj, min, pat, maj, min, iex.prefix, iex.prefix)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/OpenEXR" },
        libdirs = { "@LIBDIR@" },
        libs = { "IlmThread" },
        link_flags = { "-lpthread" },
        binaries = {},
    },
}
