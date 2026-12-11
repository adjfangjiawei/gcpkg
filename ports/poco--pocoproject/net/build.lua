-- poco-net 1.14.1 -- atomic Poco C++ Net component port (links poco-foundation).
-- Compatible upstream range: Poco 1.12.x .. 1.14.x (Net/ + cmake/PocoMacros.cmake layout).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

local ATOMIC_CMAKE = [[
cmake_minimum_required(VERSION 3.15)
project(Poco)
file(STRINGS "${PROJECT_SOURCE_DIR}/libversion" SHARED_LIBRARY_VERSION)
file(STRINGS "${PROJECT_SOURCE_DIR}/VERSION" PACKAGE_VERSION)
string(REGEX REPLACE "^([0-9]+\\.[0-9]+\\.[0-9]+).*" "\\1" PROJECT_VERSION "${PACKAGE_VERSION}")
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
include(GNUInstallDirs)
include(PocoMacros)
option(BUILD_SHARED_LIBS "Build shared libraries" OFF)
option(ENABLE_TESTS "Build tests" OFF)
option(ENABLE_SAMPLES "Build samples" OFF)
include(DefinePlatformSpecific)
set(PocoConfigPackageLocation "${CMAKE_INSTALL_LIBDIR}/cmake/Poco")
find_package(PocoFoundation REQUIRED PATHS ${CMAKE_PREFIX_PATH} PATH_SUFFIXES lib/cmake/Poco lib64/cmake/Poco)
add_subdirectory(Net)
]]

return recipe.cmake {
    name = "poco--pocoproject/net",
    version = "1.14.1",
    license = "BSL-1.0",
    homepage = "https://pocoproject.org",
    description = "Poco Net TCP/UDP/HTTP/WebSocket networking component (atomic)",
    source = {
        url = "https://codeload.github.com/pocoproject/poco/tar.gz/refs/tags/poco-1.14.1-release",
        strip = 1,
    },
    dependencies = { "poco--pocoproject/foundation" },
    cmake = { defines = {} },
    pre_build = function(ctx)
        -- Replace monolithic 592-line root CMakeLists.txt with lean atomic entry (<0.5s configure).
        fs.write(util.join(ctx.src, "CMakeLists.txt"), ATOMIC_CMAKE)
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "PocoNet" },
        binaries = {},
    },
}
