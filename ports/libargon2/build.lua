-- libargon2 20190702 -- atomic Argon2 password-hashing C library (no CLI binary).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "libargon2",
    version = "20190702",
    license = "CC0-1.0 OR Apache-2.0",
    homepage = "https://github.com/P-H-C/phc-winner-argon2",
    description = "Atomic reference C library for Argon2 (Argon2d, Argon2i, Argon2id) password hashing",
    source = {
        url = "https://codeload.github.com/P-H-C/phc-winner-argon2/tar.gz/refs/tags/20190702",
        strip = 1,
    },
    dependencies = {},
    pre_build = function(ctx)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), [[
cmake_minimum_required(VERSION 3.16)
project(argon2 LANGUAGES C)
option(BUILD_SHARED_LIBS "Build shared libargon2" OFF)
option(ARGON2_NO_THREADS "Disable POSIX threads in libargon2" OFF)
option(ARGON2_USE_REF "Use portable reference backend instead of SIMD opt.c" OFF)
set(ARGON2_SRCS
  src/argon2.c
  src/core.c
  src/blake2/blake2b.c
  src/thread.c
  src/encoding.c
)
if(ARGON2_USE_REF)
  list(APPEND ARGON2_SRCS src/ref.c)
else()
  list(APPEND ARGON2_SRCS src/opt.c)
endif()
add_library(argon2 ${ARGON2_SRCS})
target_include_directories(argon2 PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>"
  "$<INSTALL_INTERFACE:include>"
)
target_include_directories(argon2 PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/src")
if(ARGON2_NO_THREADS)
  target_compile_definitions(argon2 PUBLIC ARGON2_NO_THREADS)
else()
  target_link_libraries(argon2 PUBLIC pthread)
endif()
install(TARGETS argon2 ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES include/argon2.h DESTINATION include)
]])
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "argon2" },
        link_flags = { "-lpthread" },
        binaries = {},
    },
}
