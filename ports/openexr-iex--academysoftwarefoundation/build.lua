-- openexr-iex 3.3.2 -- atomic OpenEXR Iex exception handling library (zero deps).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "openexr-iex--academysoftwarefoundation",
    version = "3.3.2",
    license = "BSD-3-Clause",
    homepage = "https://openexr.com",
    description = "Atomic OpenEXR Iex C++ exception-handling library (decoupled from full OpenEXR)",
    source = {
        url = "https://codeload.github.com/AcademySoftwareFoundation/openexr/tar.gz/refs/tags/v3.3.2",
        strip = 1,
        extract_paths = { "*/src/lib/Iex/*", "*/cmake/IexConfig.h.in" },
    },
    dependencies = {},
    pre_build = function(ctx)
        local ver = ctx.version or "3.3.2"
        local maj, min, pat = ver:match("^(%d+)%.(%d+)%.(%d+)")
        maj, min, pat = maj or "3", min or "3", pat or "2"
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(Iex VERSION %s.%s.%s LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
file(MAKE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR")
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR/OpenEXRConfig.h"
"#pragma once\n#define OPENEXR_VERSION_MAJOR %s\n#define OPENEXR_VERSION_MINOR %s\n#define OPENEXR_VERSION_PATCH %s\n#define OPENEXR_EXPORT\n#define OPENEXR_EXPORT_TYPE\n#define OPENEXR_EXPORT_ENUM\n#define OPENEXR_HIDDEN\n#define OPENEXR_EXPORT_TEMPLATE_TYPE\n#define OPENEXR_EXPORT_EXTERN_TEMPLATE\n")
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR/IexConfig.h"
"#pragma once\n#define IEX_INTERNAL_NAMESPACE Iex_%s_%s\n#define IEX_NAMESPACE Iex\n#define IEX_INTERNAL_NAMESPACE_HEADER_ENTER namespace IEX_INTERNAL_NAMESPACE {\n#define IEX_INTERNAL_NAMESPACE_HEADER_EXIT }\n#define IEX_INTERNAL_NAMESPACE_SOURCE_ENTER namespace IEX_INTERNAL_NAMESPACE {\n#define IEX_INTERNAL_NAMESPACE_SOURCE_EXIT }\n")
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR/IexConfigInternal.h" "#pragma once\n#define HAVE_UCONTEXT_H 1\n")
file(GLOB IEX_SRCS "src/lib/Iex/*.cpp")
file(GLOB IEX_HDRS "src/lib/Iex/*.h")
add_library(Iex ${IEX_SRCS})
target_compile_definitions(Iex PRIVATE IEX_EXPORTS)
target_include_directories(Iex PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR>"
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src/lib/Iex>"
  "$<INSTALL_INTERFACE:include>"
  "$<INSTALL_INTERFACE:include/OpenEXR>")
install(TARGETS Iex ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES ${IEX_HDRS} "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR/IexConfig.h" "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR/OpenEXRConfig.h" DESTINATION include/OpenEXR)
]], maj, min, pat, maj, min, pat, maj, min)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/OpenEXR" },
        libdirs = { "@LIBDIR@" },
        libs = { "Iex" },
        binaries = {},
    },
}
