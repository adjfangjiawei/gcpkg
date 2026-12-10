-- libbz2 1.0.8 -- atomic bzip2 C compression library (no CLI tools).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "libbz2",
    version = "1.0.8",
    license = "bzip2-1.0.6",
    homepage = "https://sourceware.org/bzip2/",
    description = "Atomic libbz2 lossless block-sorting compression C library (no CLI binaries)",
    source = {
        url = "https://sourceware.org/pub/bzip2/bzip2-1.0.8.tar.gz",
        sha256 = "ab5a03176ee106d3f0fa90e381da478ddae405918153cca248e682cd0c4a2269",
        strip = 1,
    },
    dependencies = {},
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
