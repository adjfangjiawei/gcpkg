-- bzip2-cli 1.0.8 -- atomic bzip2/bzip2recover command-line utilities linking libbz2.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "bzip2-cli",
    version = "1.0.8",
    license = "bzip2-1.0.6",
    homepage = "https://sourceware.org/bzip2/",
    description = "Atomic bzip2, bunzip2, bzcat, and bzip2recover CLI utilities (links libbz2)",
    source = {
        url = "https://sourceware.org/pub/bzip2/bzip2-1.0.8.tar.gz",
        sha256 = "ab5a03176ee106d3f0fa90e381da478ddae405918153cca248e682cd0c4a2269",
        strip = 1,
    },
    dependencies = { "libbz2" },
    pre_build = function(ctx)
        local lib = assert(ctx.dep("libbz2"), "missing libbz2")
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(bzip2_cli LANGUAGES C)
add_executable(bzip2_bin bzip2.c)
set_target_properties(bzip2_bin PROPERTIES OUTPUT_NAME bzip2)
target_include_directories(bzip2_bin PRIVATE "%s/include")
target_link_directories(bzip2_bin PRIVATE "%s/lib")
target_link_libraries(bzip2_bin PRIVATE -lbz2)
add_executable(bzip2recover bzip2recover.c)
install(TARGETS bzip2_bin bzip2recover RUNTIME DESTINATION bin)
]], lib.prefix, lib.prefix)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    post_install = function(ctx)
        local bin = util.join(ctx.prefix, "bin")
        ctx.exec({ "ln", "-sf", "bzip2", util.join(bin, "bunzip2") }, { log = ctx.log })
        ctx.exec({ "ln", "-sf", "bzip2", util.join(bin, "bzcat") }, { log = ctx.log })
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = {}, libdirs = {}, libs = {}, binaries = { "@PREFIX@/bin" } },
}
