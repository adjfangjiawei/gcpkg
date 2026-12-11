-- md4c-html 0.5.2 -- atomic MD4C HTML renderer (links against md4c-core).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return recipe.cmake {
    name = "md4c--mity/html",
    version = "0.5.2",
    license = "MIT",
    homepage = "https://github.com/mity/md4c",
    description = "Atomic MD4C Markdown-to-HTML renderer library (depends on md4c-core)",
    source = { url = "https://codeload.github.com/mity/md4c/tar.gz/refs/tags/release-0.5.2", strip = 1 },
    dependencies = { "md4c--mity/core" },
    pre_build = function(ctx)
        local core = assert(ctx.dep("md4c--mity/core"))
        local coreLib = util.join(core.prefix, "lib", "libmd4c.a")
        fs.write(util.join(ctx.src, "CMakeLists.txt"), string.format([[
cmake_minimum_required(VERSION 3.16)
project(md4c-html VERSION 0.5.2 LANGUAGES C)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
add_library(md4c-html src/md4c-html.c src/entity.c)
target_include_directories(md4c-html PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src>"
  "$<BUILD_INTERFACE:%s/include>"
  "$<INSTALL_INTERFACE:include>")
target_link_libraries(md4c-html PUBLIC "%s")
install(TARGETS md4c-html ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES src/md4c-html.h DESTINATION include)
]], core.prefix, fs.isfile(coreLib) and coreLib or "-lmd4c"))
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "md4c-html" }, binaries = {} },
}
