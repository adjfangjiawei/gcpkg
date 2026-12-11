-- md4c-core 0.5.2 -- atomic CommonMark SAX Markdown parser (zero HTML renderer bloat).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "md4c--mity/core",
    version = "0.5.2",
    license = "MIT",
    homepage = "https://github.com/mity/md4c",
    description = "Atomic MD4C core CommonMark SAX Markdown parser (zero deps, no HTML renderer)",
    source = { url = "https://codeload.github.com/mity/md4c/tar.gz/refs/tags/release-0.5.2", strip = 1 },
    dependencies = {},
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
