-- cmark-cli 0.31.1 -- atomic CommonMark CLI converter linking installed libcmark.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    pre_build = function(ctx)
        local lib = assert(ctx.dep("cmark--commonmark/lib"), "missing libcmark")
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(cmark_cli LANGUAGES C)
add_executable(cmark_bin src/main.c)
set_target_properties(cmark_bin PROPERTIES OUTPUT_NAME cmark)
target_include_directories(cmark_bin PRIVATE "%s/include" "${CMAKE_CURRENT_SOURCE_DIR}/src")
target_link_directories(cmark_bin PRIVATE "%s/lib")
target_link_libraries(cmark_bin PRIVATE -lcmark)
install(TARGETS cmark_bin RUNTIME DESTINATION bin)
]], lib.prefix, lib.prefix)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = {}, libdirs = {}, libs = {}, binaries = { "@PREFIX@/bin" } },
}
