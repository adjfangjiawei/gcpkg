-- Atomic zlib (`ports/zlib--madler`): lightweight 15-file CMake build supporting multi-version
-- coexistence (1.2.13 / 1.3.1+), VERSION/SOVERSION, `$ORIGIN` RPATH, pure relative ZLIBConfig.cmake & zlib.pc.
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
        local ver = tostring(ctx.version or "1.3.1")
        local sover = "1"
        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
        local rpath = (targetOs == "macos") and "@loader_path" or "$ORIGIN"

        local spec = recipe.define {
            kind = "cmake",
            pre_build = function(c)
                local posixDefs = (targetOs ~= "windows") and "HAVE_UNISTD_H HAVE_STDARG_H Z_HAVE_UNISTD_H _LARGEFILE64_SOURCE=1" or ""
                c.fs.write(util.join(c.src, "CMakeLists.txt"), string.format([[
cmake_minimum_required(VERSION 3.16)
project(zlib VERSION %s LANGUAGES C)
option(BUILD_SHARED_LIBS "Build shared libz" OFF)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_INSTALL_RPATH "%s")
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)

add_library(z
  adler32.c compress.c crc32.c deflate.c
  gzclose.c gzlib.c gzread.c gzwrite.c
  infback.c inffast.c inflate.c inftrees.c
  trees.c uncompr.c zutil.c
)
target_include_directories(z PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
  "$<INSTALL_INTERFACE:include>"
)
if(NOT WIN32)
  target_compile_definitions(z PRIVATE %s)
endif()
set_target_properties(z PROPERTIES
  OUTPUT_NAME z
  VERSION %s
  SOVERSION %s
)
install(TARGETS z ARCHIVE DESTINATION lib LIBRARY DESTINATION lib RUNTIME DESTINATION bin)
install(FILES zlib.h zconf.h DESTINATION include)
]], ver, rpath, posixDefs, ver, sover))
            end,
            cmake = { generator = "Ninja" },
            post_install = function(c)
                local fs = c.fs
                assert(fs.isfile(util.join(c.prefix, "include", "zlib.h")), "zlib: missing include/zlib.h")
                local docDir = util.join(c.prefix, "share", "doc", "zlib")
                fs.mkdirs(docDir)
                for _, f in ipairs({ "LICENSE", "README" }) do
                    local s = util.join(c.src, f)
                    if fs.isfile(s) then fs.copy(s, util.join(docDir, f)) end
                end
                local names = atomic.shared_lib_names("z", ver, sover, targetOs)
                atomic.write_cmake_config({
                    prefix = c.prefix,
                    package = "ZLIB",
                    target = "ZLIB::ZLIB",
                    version = ver,
                    kind = isShared and "SHARED" or "STATIC",
                    location = "lib/" .. (isShared and names.real or names.static),
                    soname = isShared and names.soname or nil,
                })
                atomic.write_pc({
                    prefix = c.prefix,
                    name = "zlib",
                    file = "zlib",
                    description = "zlib compression library",
                    version = ver,
                    libs = { "-lz" },
                })
            end,
            exports = {
                includes = { "@PREFIX@/include" },
                libdirs = { "@LIBDIR@" },
                libs = { "z" },
            },
        }
        local res = spec.build(ctx)
        res.linkage = isShared and "shared" or "static"
        return res
    end,
}
