-- Atomic `ports/expat--libexpat/libexpat`: lightweight 3-file CMake build, generated expat_config.h,
-- VERSION/SOVERSION, `$ORIGIN`, pure relative expatConfig.cmake & expat.pc.
local util = require("gcpkg.util")

return {
    build = function(ctx)
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end

        local recipe = ctx.use("plugins/recipe")
        local atomic = recipe.atomic
        local isShared = (ctx.active_features and ctx.active_features.shared == true)
        local ver = tostring(ctx.version or "2.7.1")
        local sover = "1"
        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
        local endian = (ctx.target_facts and ctx.target_facts.endian) or "little"
        local rpath = (targetOs == "macos") and "@loader_path" or "$ORIGIN"

        local spec = recipe.define {
            kind = "cmake",
            pre_build = function(c)
                local macros = {
                    BYTEORDER = (endian == "big") and 4321 or 1234,
                    HAVE_MEMMOVE = true,
                    HAVE_STDINT_H = true,
                    HAVE_STDLIB_H = true,
                    HAVE_STRING_H = true,
                    HAVE_SYS_TYPES_H = true,
                    XML_CONTEXT_BYTES = 1024,
                    XML_DTD = true,
                    XML_NS = true,
                    XML_GE = 1,
                }
                if targetOs ~= "windows" then
                    macros.HAVE_UNISTD_H = true
                    macros.HAVE_DLFCN_H = true
                    macros.HAVE_FCNTL_H = true
                    macros.HAVE_MMAP = true
                    macros.XML_DEV_URANDOM = true
                end
                if targetOs == "linux" then
                    macros.HAVE_GETRANDOM = true
                elseif targetOs == "macos" or targetOs == "freebsd" then
                    macros.HAVE_ARC4RANDOM_BUF = true
                end
                atomic.render_config_h({
                    output = util.join(c.src, "expat_config.h"),
                    guard = "EXPAT_CONFIG_H",
                    macros = macros,
                })
                local staticDef = isShared and "" or "XML_STATIC"
                c.fs.write(util.join(c.src, "CMakeLists.txt"), string.format([[
cmake_minimum_required(VERSION 3.16)
project(expat VERSION %s LANGUAGES C)
option(BUILD_SHARED_LIBS "Build shared libexpat" OFF)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_INSTALL_RPATH "%s")
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)

add_library(expat
  lib/xmlparse.c
  lib/xmlrole.c
  lib/xmltok.c
)
target_include_directories(expat PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/lib>"
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
  "$<INSTALL_INTERFACE:include>"
)
target_compile_definitions(expat PRIVATE HAVE_EXPAT_CONFIG_H)
if(NOT BUILD_SHARED_LIBS AND "%s" STREQUAL "XML_STATIC")
  target_compile_definitions(expat PUBLIC XML_STATIC)
endif()
set_target_properties(expat PROPERTIES
  OUTPUT_NAME expat
  VERSION %s
  SOVERSION %s
)
install(TARGETS expat ARCHIVE DESTINATION lib LIBRARY DESTINATION lib RUNTIME DESTINATION bin)
install(FILES lib/expat.h lib/expat_external.h expat_config.h DESTINATION include)
]], ver, rpath, staticDef, ver, sover))
            end,
            cmake = { generator = "Ninja" },
            post_install = function(c)
                local fs = c.fs
                assert(fs.isfile(util.join(c.prefix, "include", "expat.h")), "libexpat: missing include/expat.h")
                local lic = util.join(c.src, "COPYING")
                if fs.isfile(lic) then
                    fs.mkdirs(util.join(c.prefix, "share", "doc", "expat"))
                    fs.copy(lic, util.join(c.prefix, "share", "doc", "expat", "COPYING"))
                end
                local names = atomic.shared_lib_names("expat", ver, sover, targetOs)
                atomic.write_cmake_config({
                    prefix = c.prefix,
                    package = "expat",
                    target = "expat::expat",
                    version = ver,
                    kind = isShared and "SHARED" or "STATIC",
                    location = "lib/" .. (isShared and names.real or names.static),
                    soname = isShared and names.soname or nil,
                    compile_definitions = isShared and {} or { "XML_STATIC" },
                })
                atomic.write_pc({
                    prefix = c.prefix,
                    name = "expat",
                    file = "expat",
                    description = "expat XML parser",
                    version = ver,
                    libs = { "-lexpat" },
                    cflags = isShared and {} or { "-DXML_STATIC" },
                })
            end,
            exports = {
                includes = { "@PREFIX@/include" },
                libdirs = { "@LIBDIR@" },
                libs = { "expat" },
                defines = isShared and {} or { "XML_STATIC" },
                binaries = {},
            },
        }
        local res = spec.build(ctx)
        res.linkage = isShared and "shared" or "static"
        return res
    end,
}
