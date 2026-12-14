-- Pure zero-rebuild umbrella composition for `ports/curl` (forwards libcurl + cli exports).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode == "external" then
            return ctx.use("plugins/channels/external").bind_external(ctx, ctx.mode_def.probe or {})
        end
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            local fn = ch.install or ch.install_pkg
            return fn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end
        local res = ctx.use("plugins/recipe").meta({}).build(ctx)
        local lib = ctx.dep("ports/curl/libcurl")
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
        local cli = ctx.dep("ports/curl/cli")
        if cli and cli.binaries then
            res.binaries = cli.binaries
            res.bin_map = cli.bin_map
        end
        return res
    end,
}
