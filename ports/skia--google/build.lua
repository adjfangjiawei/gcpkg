-- Pure zero-rebuild umbrella composition for `ports/skia--google` (forwards libskia exports).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local res = ctx.use("plugins/recipe").meta({}).build(ctx)
        local lib = ctx.dep("ports/skia--google/libskia")
        if lib then
            res.includes = lib.includes
            res.libdirs = lib.libdirs
            res.libs = lib.libs
            res.defines = lib.defines
            res.linkage = lib.linkage
            res.cmake_package = lib.cmake_package
            res.cmake_target = lib.cmake_target
            res.pc_name = lib.pc_name
            if lib.prefix then
                res.pkgconfig_dirs = { util.join(lib.prefix, "lib", "pkgconfig") }
            end
        end
        return res
    end,
    formal_install = function(ctx)
        local ver = tostring(ctx.version or "148.0.0")
        local vfs = ctx.fs
        ctx.intent.record("umbrella_compose", ctx.name, { version = ver, members = { "ports/skia--google/libskia" } }, "ok")
        local metaDir = util.join(ctx.prefix, "share", "gcpkg")
        vfs.mkdirs(metaDir)
        vfs.write(util.join(metaDir, "umbrella.txt"), "ports/skia--google " .. ver .. "\n")
        local res = { meta_only = true, includes = {}, libdirs = {}, libs = {} }
        local lib = ctx.dep("ports/skia--google/libskia")
        if lib then
            res.includes = lib.includes or {}
            res.libdirs = lib.libdirs or {}
            res.libs = lib.libs or {}
            res.defines = lib.defines
            res.linkage = lib.linkage
            res.cmake_package = lib.cmake_package
            res.cmake_target = lib.cmake_target
            res.pc_name = lib.pc_name
            if lib.prefix then
                res.pkgconfig_dirs = { util.join(lib.prefix, "lib", "pkgconfig") }
            end
        end
        return res
    end,
}
