-- Atomic `ports/xz--tukaani-project/liblzma`: pure library build (all CLI/docs/tests disabled),
-- `$ORIGIN` RPATH, pure relative LibLZMAConfig.cmake & liblzma.pc.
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
        local ver = tostring(ctx.version or "5.8.1")
        local sover = "5"
        local targetOs = (ctx.target_facts and ctx.target_facts.os) or "linux"
        local rpath = (targetOs == "macos") and "@loader_path" or "$ORIGIN"

        local spec = recipe.define {
            kind = "cmake",
            cmake = {
                generator = "Ninja",
                args = {
                    "-DXZ_TOOL_XZ=OFF",
                    "-DXZ_TOOL_XZDEC=OFF",
                    "-DXZ_TOOL_LZMADEC=OFF",
                    "-DXZ_TOOL_LZMAINFO=OFF",
                    "-DXZ_TOOL_SCRIPTS=OFF",
                    "-DXZ_DOC=OFF",
                    "-DXZ_NLS=OFF",
                    "-DBUILD_TESTING=OFF",
                    "-DTUKLIB_CPUCORES_SYSCONF=1",
                    "-DTUKLIB_PHYSMEM_SYSCONF=1",
                    "-DCMAKE_POSITION_INDEPENDENT_CODE=ON",
                    "-DCMAKE_INSTALL_RPATH=" .. rpath,
                    "-DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF",
                },
            },
            post_install = function(c)
                local fs = c.fs
                assert(fs.isfile(util.join(c.prefix, "include", "lzma.h")), "liblzma: missing include/lzma.h")
                local lic = util.join(c.src, "COPYING")
                if fs.isfile(lic) then
                    fs.mkdirs(util.join(c.prefix, "share", "doc", "xz"))
                    fs.copy(lic, util.join(c.prefix, "share", "doc", "xz", "COPYING"))
                end
                local names = atomic.shared_lib_names("lzma", ver, sover, targetOs)
                atomic.write_cmake_config({
                    prefix = c.prefix,
                    package = "LibLZMA",
                    target = "LibLZMA::LibLZMA",
                    version = ver,
                    kind = isShared and "SHARED" or "STATIC",
                    location = "lib/" .. (isShared and names.real or names.static),
                    soname = isShared and names.soname or nil,
                    link_libraries = (targetOs ~= "windows") and { "pthread" } or {},
                    compile_definitions = isShared and {} or { "LZMA_API_STATIC" },
                })
                atomic.write_pc({
                    prefix = c.prefix,
                    name = "liblzma",
                    file = "liblzma",
                    description = "General purpose data compression library",
                    version = ver,
                    libs = { "-llzma" },
                    libs_private = (targetOs ~= "windows") and { "-pthread" } or {},
                    cflags = isShared and {} or { "-DLZMA_API_STATIC" },
                })
            end,
            exports = {
                includes = { "@PREFIX@/include" },
                libdirs = { "@LIBDIR@" },
                libs = { "lzma" },
                defines = isShared and {} or { "LZMA_API_STATIC" },
                binaries = {},
            },
        }
        local res = spec.build(ctx)
        res.linkage = isShared and "shared" or "static"
        return res
    end,
}
