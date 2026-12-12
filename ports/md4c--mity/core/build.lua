-- md4c-core 0.5.2 -- atomic CommonMark SAX Markdown parser (zero HTML renderer bloat).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    pre_build = function(ctx)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), [[
cmake_minimum_required(VERSION 3.16)
project(md4c VERSION 0.5.2 LANGUAGES C)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
add_library(md4c src/md4c.c)
target_include_directories(md4c PUBLIC "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src>" "$<INSTALL_INTERFACE:include>")
install(TARGETS md4c ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES src/md4c.h DESTINATION include)
]])
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "md4c" }, binaries = {} },
}
