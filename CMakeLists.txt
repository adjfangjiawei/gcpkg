cmake_minimum_required(VERSION 3.28)

# gcpkg: a minimal, zero-business-knowledge C++20 microkernel + Lua 5.4 runtime.
# Strictly 7 irreducible OS/VM primitives — NO libcurl, NO libarchive, NO OpenSSL,
# NO compiler interceptor (all live in external plugins/).
project(gcpkg LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)

option(GCPKG_USE_LLD "Prefer lld linker when available on ELF hosts" ON)

# Prefer lld when available on ELF hosts.
if (GCPKG_USE_LLD AND NOT WIN32 AND NOT APPLE)
    find_program(GCPKG_LLD_EXECUTABLE NAMES ld.lld lld ld.lld-23 ld.lld-22 ld.lld-20
        HINTS /usr/lib/llvm-23/bin /usr/lib/llvm-22/bin /usr/lib/llvm-20/bin)
    if (GCPKG_LLD_EXECUTABLE AND NOT CMAKE_EXE_LINKER_FLAGS MATCHES "-fuse-ld=")
        get_filename_component(GCPKG_LLD_DIR "${GCPKG_LLD_EXECUTABLE}" DIRECTORY)
        add_link_options("-B${GCPKG_LLD_DIR}" "-fuse-ld=lld")
        message(STATUS "gcpkg linker      : lld (${GCPKG_LLD_EXECUTABLE})")
    endif()
endif()

if (WIN32 AND DEFINED GCPKG_LUA_INCLUDE_DIR AND DEFINED GCPKG_LUA_LIBRARY
          AND DEFINED GCPKG_YAMLCPP_INCLUDE_DIR AND DEFINED GCPKG_YAMLCPP_LIBRARY)
    add_library(PkgConfig::LUA UNKNOWN IMPORTED)
    set_target_properties(PkgConfig::LUA PROPERTIES
        IMPORTED_LOCATION "${GCPKG_LUA_LIBRARY}"
        INTERFACE_INCLUDE_DIRECTORIES "${GCPKG_LUA_INCLUDE_DIR}"
    )
    set(LUA_INCLUDE_DIRS "${GCPKG_LUA_INCLUDE_DIR}")
    set(LUA_VERSION "5.4-win")

    add_library(PkgConfig::YAMLCPP UNKNOWN IMPORTED)
    set_target_properties(PkgConfig::YAMLCPP PROPERTIES
        IMPORTED_LOCATION "${GCPKG_YAMLCPP_LIBRARY}"
        INTERFACE_INCLUDE_DIRECTORIES "${GCPKG_YAMLCPP_INCLUDE_DIR}"
        INTERFACE_COMPILE_DEFINITIONS "YAML_CPP_STATIC_DEFINE"
    )
    set(YAMLCPP_VERSION "0.8-win")
else()
    find_package(PkgConfig REQUIRED)
    pkg_check_modules(LUA REQUIRED IMPORTED_TARGET lua5.4)
    pkg_check_modules(YAMLCPP REQUIRED IMPORTED_TARGET yaml-cpp)
endif()

add_subdirectory(Source/Core)

# Install stable C plugin ABI header alongside share/gcpkg for relocated binaries.
install(FILES Source/Core/PluginABI.h DESTINATION share/gcpkg/include)

# The Lua microkernel and port roots are data/scripts, not compiled code.
install(DIRECTORY lua/ DESTINATION share/gcpkg/lua)
if (EXISTS "${CMAKE_SOURCE_DIR}/plugins")
    install(DIRECTORY plugins/ DESTINATION share/gcpkg/plugins)
endif()
if (EXISTS "${CMAKE_SOURCE_DIR}/sys-ports")
    install(DIRECTORY sys-ports/ DESTINATION share/gcpkg/sys-ports)
endif()
if (EXISTS "${CMAKE_SOURCE_DIR}/ports")
    install(DIRECTORY ports/ DESTINATION share/gcpkg/ports)
endif()

message(STATUS "gcpkg source root : ${CMAKE_SOURCE_DIR}")
message(STATUS "gcpkg Lua 5.4     : ${LUA_VERSION}")
message(STATUS "gcpkg yaml-cpp    : ${YAMLCPP_VERSION}")
