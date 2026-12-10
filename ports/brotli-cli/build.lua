-- brotli-cli 1.1.0 -- atomic Brotli command-line utility linking brotli-common/dec/enc.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "brotli-cli",
    version = "1.1.0",
    license = "MIT",
    homepage = "https://github.com/google/brotli",
    description = "Atomic Brotli command-line compression utility (links brotli-common, brotli-dec, brotli-enc)",
    source = {
        url = "https://codeload.github.com/google/brotli/tar.gz/refs/tags/v1.1.0",
        strip = 1,
    },
    dependencies = { "brotli-common", "brotli-dec", "brotli-enc" },
    pre_build = function(ctx)
        local c = assert(ctx.dep("brotli-common"), "missing brotli-common")
        local d = assert(ctx.dep("brotli-dec"), "missing brotli-dec")
        local e = assert(ctx.dep("brotli-enc"), "missing brotli-enc")
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(brotli_cli LANGUAGES C)
add_executable(brotli_bin c/tools/brotli.c)
set_target_properties(brotli_bin PROPERTIES OUTPUT_NAME brotli)
target_include_directories(brotli_bin PRIVATE "%s/include" "%s/include" "%s/include" "${CMAKE_CURRENT_SOURCE_DIR}/c/include")
target_link_directories(brotli_bin PRIVATE "%s/lib" "%s/lib" "%s/lib")
target_link_libraries(brotli_bin PRIVATE -lbrotlienc -lbrotlidec -lbrotlicommon m)
install(TARGETS brotli_bin RUNTIME DESTINATION bin)
]], c.prefix, d.prefix, e.prefix, e.prefix, d.prefix, c.prefix)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = {}, libdirs = {}, libs = {}, binaries = { "@PREFIX@/bin" } },
}
