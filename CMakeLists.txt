cmake_minimum_required(VERSION 3.28)

# gcpkg: a minimal C++ bootstrap runtime + a Lua-driven atomic package/project engine.
project(gcpkg LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)

# Default #1 priority linker: prefer lld over GNU ld when available.
find_program(GCPKG_LLD_EXECUTABLE NAMES ld.lld lld ld.lld-23 ld.lld-22 ld.lld-20
    HINTS /usr/lib/llvm-23/bin /usr/lib/llvm-22/bin /usr/lib/llvm-20/bin)
if (GCPKG_LLD_EXECUTABLE AND NOT CMAKE_EXE_LINKER_FLAGS MATCHES "-fuse-ld=")
    get_filename_component(GCPKG_LLD_DIR "${GCPKG_LLD_EXECUTABLE}" DIRECTORY)
    add_link_options("-B${GCPKG_LLD_DIR}" "-fuse-ld=lld")
    message(STATUS "gcpkg linker      : lld (${GCPKG_LLD_EXECUTABLE})")
endif()

find_package(PkgConfig REQUIRED)
pkg_check_modules(LUA REQUIRED IMPORTED_TARGET lua5.4)
pkg_check_modules(YAMLCPP REQUIRED IMPORTED_TARGET yaml-cpp)

option(GCPKG_BUILTIN_ARCHIVE "Link libarchive directly into gcpkg for pure zero-host-tar bootstrap" ON)
option(GCPKG_BUILTIN_HTTP "Link libcurl directly into gcpkg for pure zero-host-curl bootstrap" ON)
option(GCPKG_BUILTIN_SHA256 "Link OpenSSL libcrypto directly into gcpkg for pure in-process SHA-256" ON)

if (GCPKG_BUILTIN_ARCHIVE)
    pkg_check_modules(LIBARCHIVE IMPORTED_TARGET libarchive)
endif()
if (GCPKG_BUILTIN_HTTP)
    pkg_check_modules(LIBCURL IMPORTED_TARGET libcurl)
endif()
if (GCPKG_BUILTIN_SHA256)
    pkg_check_modules(LIBCRYPTO IMPORTED_TARGET libcrypto)
endif()

add_subdirectory(Source/Core)
add_subdirectory(Source/Intercept)

# The Lua engine and the port registry are data, not compiled code: adding a
# build-system adapter or a library port never requires recompiling gcpkg.
install(DIRECTORY lua/ DESTINATION share/gcpkg/lua)
install(DIRECTORY core-ports/ DESTINATION share/gcpkg/core-ports)
install(DIRECTORY ports/ DESTINATION share/gcpkg/ports)
install(DIRECTORY examples/ DESTINATION share/gcpkg/examples)

message(STATUS "gcpkg source root : ${CMAKE_SOURCE_DIR}")
message(STATUS "gcpkg Lua 5.4     : ${LUA_VERSION}")
message(STATUS "gcpkg yaml-cpp    : ${YAMLCPP_VERSION}")
