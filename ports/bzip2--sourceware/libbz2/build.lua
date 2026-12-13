-- Atomic `ports/bzip2--sourceware/libbz2`: 7-file pure CMake build, VERSION/SOVERSION,
-- `$ORIGIN` RPATH, pure relative BZip2Config.cmake & bzip2.pc.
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
        local ver = tostring(ctx.version or "1.0.8")
        local sover = "1.0"
        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
        local rpath = (targetOs == "macos") and "@loader_path" or "$ORIGIN"

        local spec = recipe.define {
            kind = "cmake",
            pre_build = function(c)
                c.fs.write(util.join(c.src, "CMakeLists.txt"), string.format([[
cmake_minimum_required(VERSION 3.16)
project(bz2 VERSION %s LANGUAGES C)
option(BUILD_SHARED_LIBS "Build shared libbz2" OFF)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_INSTALL_RPATH "%s")
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)

add_library(bz2
  blocksort.c huffman.c crctable.c randtable.c
  compress.c decompress.c bzlib.c
)
target_include_directories(bz2 PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
  "$<INSTALL_INTERFACE:include>"
)
set_target_properties(bz2 PROPERTIES
  OUTPUT_NAME bz2
  VERSION %s
  SOVERSION %s
)
install(TARGETS bz2 ARCHIVE DESTINATION lib LIBRARY DESTINATION lib RUNTIME DESTINATION bin)
install(FILES bzlib.h DESTINATION include)
]], ver, rpath, ver, sover))
            end,
            cmake = { generator = "Ninja" },
            post_install = function(c)
                local fs = c.fs
                assert(fs.isfile(util.join(c.prefix, "include", "bzlib.h")), "libbz2: missing include/bzlib.h")
                local lic = util.join(c.src, "LICENSE")
                if fs.isfile(lic) then
                    fs.mkdirs(util.join(c.prefix, "share", "doc", "bzip2"))
                    fs.copy(lic, util.join(c.prefix, "share", "doc", "bzip2", "LICENSE"))
                end
                local names = atomic.shared_lib_names("bz2", ver, sover, targetOs)
                atomic.write_cmake_config({
                    prefix = c.prefix,
                    package = "BZip2",
                    target = "BZip2::BZip2",
                    version = ver,
                    kind = isShared and "SHARED" or "STATIC",
                    location = "lib/" .. (isShared and names.real or names.static),
                    soname = isShared and names.soname or nil,
                })
                atomic.write_pc({
                    prefix = c.prefix,
                    name = "bzip2",
                    file = "bzip2",
                    description = "bzip2 lossless compression library",
                    version = ver,
                    libs = { "-lbz2" },
                })
            end,
            exports = {
                includes = { "@PREFIX@/include" },
                libdirs = { "@LIBDIR@" },
                libs = { "bz2" },
                binaries = {},
            },
        }
        local res = spec.build(ctx)
        res.linkage = isShared and "shared" or "static"
        return res
    end,
}
