-- Atomic `ports/lz4/liblz4`: lightweight 5-file CMake build, VERSION/SOVERSION, `$ORIGIN`,
-- pure relative lz4Config.cmake & liblz4.pc.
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
        local ver = tostring(ctx.version or "1.10.0")
        local sover = "1"
        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
        local rpath = (targetOs == "macos") and "@loader_path" or "$ORIGIN"

        local spec = recipe.define {
            kind = "cmake",
            pre_build = function(c)
                c.fs.write(util.join(c.src, "CMakeLists.txt"), string.format([[
cmake_minimum_required(VERSION 3.16)
project(lz4 VERSION %s LANGUAGES C)
option(BUILD_SHARED_LIBS "Build shared liblz4" OFF)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_INSTALL_RPATH "%s")
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)

add_library(lz4
  lib/lz4.c lib/lz4hc.c lib/lz4frame.c lib/lz4file.c lib/xxhash.c
)
target_include_directories(lz4 PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/lib>"
  "$<INSTALL_INTERFACE:include>"
)
set_target_properties(lz4 PROPERTIES
  OUTPUT_NAME lz4
  VERSION %s
  SOVERSION %s
)
install(TARGETS lz4 ARCHIVE DESTINATION lib LIBRARY DESTINATION lib RUNTIME DESTINATION bin)
install(FILES lib/lz4.h lib/lz4hc.h lib/lz4frame.h lib/lz4file.h lib/lz4frame_static.h DESTINATION include)
]], ver, rpath, ver, sover))
            end,
            cmake = { generator = "Ninja" },
            post_install = function(c)
                local fs = c.fs
                assert(fs.isfile(util.join(c.prefix, "include", "lz4.h")), "liblz4: missing include/lz4.h")
                local lic = util.join(c.src, "LICENSE")
                if fs.isfile(lic) then
                    fs.mkdirs(util.join(c.prefix, "share", "doc", "lz4"))
                    fs.copy(lic, util.join(c.prefix, "share", "doc", "lz4", "LICENSE"))
                end
                local names = atomic.shared_lib_names("lz4", ver, sover, targetOs)
                atomic.write_cmake_config({
                    prefix = c.prefix,
                    package = "lz4",
                    target = "LZ4::lz4",
                    alias = "lz4::lz4",
                    version = ver,
                    kind = isShared and "SHARED" or "STATIC",
                    location = "lib/" .. (isShared and names.real or names.static),
                    soname = isShared and names.soname or nil,
                })
                atomic.write_pc({
                    prefix = c.prefix,
                    name = "liblz4",
                    file = "liblz4",
                    description = "extremely fast lossless compression algorithm library",
                    version = ver,
                    libs = { "-llz4" },
                })
            end,
            exports = {
                includes = { "@PREFIX@/include" },
                libdirs = { "@LIBDIR@" },
                libs = { "lz4" },
                binaries = {},
            },
        }
        local res = spec.build(ctx)
        res.linkage = isShared and "shared" or "static"
        return res
    end,
}
