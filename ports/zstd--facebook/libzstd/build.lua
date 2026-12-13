-- Atomic `ports/zstd--facebook/libzstd`: builds ONLY `libzstd` (zero CLI/tests/contrib),
-- `$ORIGIN` RPATH, pure relative zstdConfig.cmake & libzstd.pc.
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
        local ver = tostring(ctx.version or "1.5.7")
        local sover = "1"
        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
        local rpath = (targetOs == "macos") and "@loader_path" or "$ORIGIN"

        local args = {
            "-DZSTD_BUILD_PROGRAMS=OFF",
            "-DZSTD_BUILD_TESTS=OFF",
            "-DZSTD_BUILD_CONTRIB=OFF",
            "-DCMAKE_POSITION_INDEPENDENT_CODE=ON",
            "-DCMAKE_INSTALL_RPATH=" .. rpath,
            "-DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF",
        }
        if not (ctx.active_features and ctx.active_features.multithread) then
            args[#args + 1] = "-DZSTD_MULTITHREAD_SUPPORT=OFF"
        end
        if not (ctx.active_features and ctx.active_features.legacy) then
            args[#args + 1] = "-DZSTD_LEGACY_SUPPORT=OFF"
        end

        local spec = recipe.define {
            kind = "cmake",
            cmake = {
                source = "build/cmake",
                generator = "Ninja",
                args = args,
            },
            post_install = function(c)
                local fs = c.fs
                assert(fs.isfile(util.join(c.prefix, "include", "zstd.h")), "libzstd: missing include/zstd.h")
                local docDir = util.join(c.prefix, "share", "doc", "zstd")
                fs.mkdirs(docDir)
                for _, f in ipairs({ "LICENSE", "COPYING" }) do
                    local s = util.join(c.src, f)
                    if fs.isfile(s) then fs.copy(s, util.join(docDir, f)) end
                end
                local names = atomic.shared_lib_names("zstd", ver, sover, targetOs)
                local extraTarget = isShared and "zstd::libzstd_shared" or "zstd::libzstd_static"
                atomic.write_cmake_config({
                    prefix = c.prefix,
                    package = "zstd",
                    target = "zstd::libzstd",
                    alias = extraTarget,
                    version = ver,
                    kind = isShared and "SHARED" or "STATIC",
                    location = "lib/" .. (isShared and names.real or names.static),
                    soname = isShared and names.soname or nil,
                    link_libraries = (targetOs ~= "windows") and { "pthread" } or {},
                })
                atomic.write_pc({
                    prefix = c.prefix,
                    name = "libzstd",
                    file = "libzstd",
                    description = "fast lossless compression algorithm library",
                    version = ver,
                    libs = { "-lzstd" },
                    libs_private = (targetOs ~= "windows") and { "-pthread" } or {},
                })
            end,
            exports = {
                includes = { "@PREFIX@/include" },
                libdirs = { "@LIBDIR@" },
                libs = { "zstd" },
                binaries = {},
            },
        }
        local res = spec.build(ctx)
        res.linkage = isShared and "shared" or "static"
        return res
    end,
}
