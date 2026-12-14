-- Umbrella composition for `ports/libwebsockets--warmcat` (Redline 6 / §7.3).
-- Zero-rebuild forwarding of atomic `ports/libwebsockets--warmcat/libwebsockets` or OS channel projection
-- (ZERO upstream CMake configure, ZERO bundled win32port/zlib!).
return {
    resolve_inputs = function(_)
        return nil
    end,
    build = function(ctx)
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end
        local res = ctx.use("plugins/recipe").meta({}).build(ctx)
        local lib = assert(ctx.dep("ports/libwebsockets--warmcat/libwebsockets"),
            "ports/libwebsockets--warmcat: missing ports/libwebsockets--warmcat/libwebsockets")
        res.linkage = lib.linkage
        res.includes = lib.includes
        res.libdirs = lib.libdirs
        res.libs = lib.libs
        res.pkgconfig_dirs = lib.pkgconfig_dirs
        res.cmake_package = lib.cmake_package
        res.cmake_target = lib.cmake_target
        return res
    end,
}
