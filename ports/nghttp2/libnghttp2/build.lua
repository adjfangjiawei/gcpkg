-- Atomic `ports/nghttp2/libnghttp2`: pure C library-only CMake build (zero apps/tests/examples/bare shell),
-- `$ORIGIN` RPATH, pure relative nghttp2Config.cmake & libnghttp2.pc.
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
        local ver = tostring(ctx.version or "1.65.0")
        local sover = "14"
        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
        local rpath = (targetOs == "macos") and "@loader_path" or "$ORIGIN"

        local spec = recipe.define {
            kind = "cmake",
            cmake = {
                generator = "Ninja",
                args = {
                    "-DENABLE_LIB_ONLY=ON",
                    "-DENABLE_APP=OFF",
                    "-DENABLE_EXAMPLES=OFF",
                    "-DENABLE_HPACK_TOOLS=OFF",
                    "-DENABLE_DOC=OFF",
                    "-DBUILD_TESTING=OFF",
                    "-DENABLE_FAILMALLOC=OFF",
                    "-DCMAKE_POSITION_INDEPENDENT_CODE=ON",
                    "-DCMAKE_INSTALL_RPATH=" .. rpath,
                    "-DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF",
                },
            },
            post_install = function(c)
                local fs = c.fs
                assert(fs.isfile(util.join(c.prefix, "include", "nghttp2", "nghttp2.h")), "libnghttp2: missing header")
                local lic = util.join(c.src, "COPYING")
                if fs.isfile(lic) then
                    fs.mkdirs(util.join(c.prefix, "share", "doc", "nghttp2"))
                    fs.copy(lic, util.join(c.prefix, "share", "doc", "nghttp2", "COPYING"))
                end
                local names = atomic.shared_lib_names("nghttp2", ver, sover, targetOs)
                atomic.write_cmake_config({
                    prefix = c.prefix,
                    package = "nghttp2",
                    target = "nghttp2::nghttp2",
                    version = ver,
                    kind = isShared and "SHARED" or "STATIC",
                    location = "lib/" .. (isShared and names.real or names.static),
                    soname = isShared and names.soname or nil,
                    compile_definitions = isShared and {} or { "NGHTTP2_STATICLIB" },
                })
                atomic.write_pc({
                    prefix = c.prefix,
                    name = "libnghttp2",
                    file = "libnghttp2",
                    description = "HTTP/2 C library",
                    version = ver,
                    libs = { "-lnghttp2" },
                    cflags = isShared and {} or { "-DNGHTTP2_STATICLIB" },
                })
            end,
            exports = {
                includes = { "@PREFIX@/include" },
                libdirs = { "@LIBDIR@" },
                libs = { "nghttp2" },
                defines = isShared and {} or { "NGHTTP2_STATICLIB" },
                binaries = {},
            },
        }
        local res = spec.build(ctx)
        res.linkage = isShared and "shared" or "static"
        return res
    end,
}
