-- Umbrella composition for `sys-ports/libusb` (Redline 6 / §7.3).
-- Zero-rebuild forwarding of atomic `sys-ports/libusb/libusb-1.0` or OS channel projection
-- (ZERO Autotools, ZERO bare `autoreconf`!).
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
        local lib = assert(ctx.dep("sys-ports/libusb/libusb-1.0"), "sys-ports/libusb: missing sys-ports/libusb/libusb-1.0")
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
