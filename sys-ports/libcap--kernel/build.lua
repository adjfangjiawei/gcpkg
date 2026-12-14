-- Umbrella composition for `sys-ports/libcap--kernel` (Redline 6 / §7.3).
-- Zero-rebuild forwarding of atomic `sys-ports/libcap--kernel/libcap` (+ optional `libpsx`)
-- or OS channel projection (ZERO `make`, ZERO legacy recipe shim!).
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
        local cap = assert(ctx.dep("sys-ports/libcap--kernel/libcap"),
            "sys-ports/libcap--kernel: missing sys-ports/libcap--kernel/libcap")
        local psx = ctx.dep("sys-ports/libcap--kernel/libpsx")
        res.linkage = cap.linkage
        res.includes = {}
        res.libdirs = {}
        res.libs = {}
        res.pkgconfig_dirs = {}
        for _, d in ipairs({ cap, psx }) do
            if d then
                for _, v in ipairs(d.includes or {}) do res.includes[#res.includes + 1] = v end
                for _, v in ipairs(d.libdirs or {}) do res.libdirs[#res.libdirs + 1] = v end
                for _, v in ipairs(d.libs or {}) do res.libs[#res.libs + 1] = v end
                for _, v in ipairs(d.pkgconfig_dirs or {}) do res.pkgconfig_dirs[#res.pkgconfig_dirs + 1] = v end
            end
        end
        res.cmake_package = cap.cmake_package
        res.cmake_target = cap.cmake_target
        return res
    end,
}
