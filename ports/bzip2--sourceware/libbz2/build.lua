-- libbz2 1.0.8 -- atomic bzip2 C compression library (no CLI tools).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    pre_build = function(ctx)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), [[
cmake_minimum_required(VERSION 3.16)
project(bz2 LANGUAGES C)
option(BUILD_SHARED_LIBS "Build shared libbz2" OFF)
add_library(bz2
  blocksort.c
  huffman.c
  crctable.c
  randtable.c
  compress.c
  decompress.c
  bzlib.c
)
target_include_directories(bz2 PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
  "$<INSTALL_INTERFACE:include>"
)
install(TARGETS bz2 ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES bzlib.h DESTINATION include)
]])
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "bz2" },
        binaries = {},
    },
}
