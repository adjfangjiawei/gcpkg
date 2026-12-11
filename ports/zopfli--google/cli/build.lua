-- zopfli-cli 1.0.3 -- atomic Zopfli & ZopfliPNG CLI tools (links store libzopfli + libzopflipng).
local recipe = require("gcpkg.recipe")
local atomic = require("gcpkg.atomic")

return recipe.cmake {
    name = "zopfli--google/cli",
    version = "1.0.3",
    license = "Apache-2.0",
    homepage = "https://github.com/google/zopfli",
    description = "Atomic Zopfli and ZopfliPNG command-line compression tools",
    source = {
        url = "https://codeload.github.com/google/zopfli/tar.gz/refs/tags/zopfli-1.0.3",
        sha256 = "e955a7739f71af37ef3349c4fa141c648e8775bceb2195be07e86f8e638814bd",
        strip = 1,
    },
    dependencies = { "zopfli--google/libzopfli", "zopfli--google/libzopflipng" },
    pre_build = function(ctx)
        local d_z = atomic.find_dep(ctx, "zopfli--google/libzopfli")
        local d_p = atomic.find_dep(ctx, "zopfli--google/libzopflipng")
        local cm = string.format([[
cmake_minimum_required(VERSION 3.10)
project(zopfli-cli VERSION 1.0.3 LANGUAGES C CXX)
include(GNUInstallDirs)

find_library(ZOPFLI_LIB NAMES zopfli PATHS "%s/lib" NO_DEFAULT_PATH REQUIRED)
find_library(ZOPFLIPNG_LIB NAMES zopflipng PATHS "%s/lib" NO_DEFAULT_PATH REQUIRED)

add_executable(zopfli src/zopfli/zopfli_bin.c)
target_include_directories(zopfli PRIVATE src/zopfli)
target_link_libraries(zopfli PRIVATE "${ZOPFLI_LIB}")
if(UNIX AND NOT (BEOS OR HAIKU))
    target_link_libraries(zopfli PRIVATE m)
endif()

add_executable(zopflipng src/zopflipng/zopflipng_bin.cc)
target_include_directories(zopflipng PRIVATE src/zopflipng)
target_link_libraries(zopflipng PRIVATE "${ZOPFLIPNG_LIB}" "${ZOPFLI_LIB}")
if(UNIX AND NOT (BEOS OR HAIKU))
    target_link_libraries(zopflipng PRIVATE m)
endif()

install(TARGETS zopfli zopflipng RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
]], d_z.prefix, d_p.prefix)
        gcpkg.fs.write(ctx.src .. "/CMakeLists.txt", cm)
    end,
    cmake = { defines = {} },
    exports = {
        includes = {},
        libdirs = {},
        libs = {},
        binaries = { "@PREFIX@/bin" },
    },
}
