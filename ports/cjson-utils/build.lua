-- cjson-utils 1.7.18 -- atomic cJSON_Utils library (JSON Pointer, Patch, Merge Patch; links cjson-core).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "cjson-utils",
    version = "1.7.18",
    license = "MIT",
    homepage = "https://github.com/DaveGamble/cJSON",
    description = "Atomic cJSON_Utils C library (RFC 6901 Pointer, RFC 6902 Patch, RFC 7396 Merge Patch)",
    source = {
        url = "https://codeload.github.com/DaveGamble/cJSON/tar.gz/refs/tags/v1.7.18",
        strip = 1,
    },
    dependencies = { "cjson-core" },
    pre_build = function(ctx)
        local core = assert(ctx.dep("cjson-core"), "missing cjson-core")
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(cjson_utils LANGUAGES C)
option(BUILD_SHARED_LIBS "Build shared libcjson_utils" OFF)
add_library(cjson_utils cJSON_Utils.c)
target_include_directories(cjson_utils PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
  "$<BUILD_INTERFACE:%s/include>"
  "$<BUILD_INTERFACE:%s/include/cjson>"
  "$<INSTALL_INTERFACE:include>"
  "$<INSTALL_INTERFACE:include/cjson>"
)
install(TARGETS cjson_utils ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES cJSON_Utils.h DESTINATION include/cjson)
]], core.prefix, core.prefix)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/cjson" },
        libdirs = { "@LIBDIR@" },
        libs = { "cjson_utils" },
        binaries = {},
    },
}
