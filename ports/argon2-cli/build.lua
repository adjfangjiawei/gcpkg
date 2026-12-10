-- argon2-cli 20190702 -- atomic Argon2 command-line utility linking installed libargon2.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "argon2-cli",
    version = "20190702",
    license = "CC0-1.0 OR Apache-2.0",
    homepage = "https://github.com/P-H-C/phc-winner-argon2",
    description = "Atomic Argon2 command-line password hashing utility (links libargon2)",
    source = {
        url = "https://codeload.github.com/P-H-C/phc-winner-argon2/tar.gz/refs/tags/20190702",
        strip = 1,
    },
    dependencies = { "libargon2" },
    pre_build = function(ctx)
        local lib = assert(ctx.dep("libargon2"), "gcpkg: argon2-cli requires libargon2")
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(argon2_cli LANGUAGES C)
add_executable(argon2_bin src/run.c)
set_target_properties(argon2_bin PROPERTIES OUTPUT_NAME argon2)
target_include_directories(argon2_bin PRIVATE "%s/include" "${CMAKE_CURRENT_SOURCE_DIR}/src")
target_link_directories(argon2_bin PRIVATE "%s/lib")
target_link_libraries(argon2_bin PRIVATE -largon2 pthread)
install(TARGETS argon2_bin RUNTIME DESTINATION bin)
]], lib.prefix, lib.prefix)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = {},
        libdirs = {},
        libs = {},
        binaries = { "@PREFIX@/bin" },
    },
}
