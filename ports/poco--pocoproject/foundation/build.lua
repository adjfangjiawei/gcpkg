-- poco-foundation 1.14.1 -- atomic Poco C++ Foundation component port.
-- Compatible upstream range: Poco 1.12.x .. 1.14.x (Foundation/ + cmake/PocoMacros.cmake layout).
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
option(POCO_UNBUNDLED "Use external atomic ports for pcre2, zlib, utf8proc" ON)
option(POCO_ENABLE_STD_MUTEX "Use std::mutex" OFF)
option(POCO_NO_FORK_EXEC "Disable fork/exec" OFF)
option(ENABLE_TESTS "Build tests" OFF)
option(ENABLE_SAMPLES "Build samples" OFF)
if(POCO_ENABLE_STD_MUTEX)
    add_compile_definitions(POCO_ENABLE_STD_MUTEX)
endif()
if(POCO_NO_FORK_EXEC)
    add_compile_definitions(POCO_NO_FORK_EXEC=1)
endif()
include(DefinePlatformSpecific)
set(PocoConfigPackageLocation "${CMAKE_INSTALL_LIBDIR}/cmake/Poco")
add_subdirectory(Foundation)
if(POCO_UNBUNDLED)
    install(FILES cmake/FindPCRE2.cmake cmake/FindUtf8Proc.cmake DESTINATION "${PocoConfigPackageLocation}")
endif()
]]

return recipe.cmake {
    name = "poco--pocoproject/foundation",
    version = "1.14.1",
    license = "BSL-1.0",
    homepage = "https://pocoproject.org",
    description = "Poco Foundation core runtime, threads, streams, and utilities (atomic)",
    source = {
        url = "https://codeload.github.com/pocoproject/poco/tar.gz/refs/tags/poco-1.14.1-release",
        strip = 1,
    },
    dependencies = { "pcre2--pcre2project", "zlib--madler", "utf8proc--juliastrings" },
    cmake = { defines = {} },
    pre_build = function(ctx)
        -- Replace monolithic 592-line root CMakeLists.txt with lean atomic entry (no OpenSSL/DB/Apache probes).
        fs.write(util.join(ctx.src, "CMakeLists.txt"), ATOMIC_CMAKE)
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "PocoFoundation" },
        binaries = {},
    },
}
