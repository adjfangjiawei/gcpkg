-- GNU tar Software Port (`ports/tar--gnu`) (strictly separated from `plugins/acquire/gnu-tar`).
return {
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        end
        if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            return ch.install(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end
        local recipe = ctx.use("plugins/recipe")
        local spec = recipe.define {
            kind = "autotools",
            autotools = {
                args = { "--disable-nls", "--without-selinux", "--without-xattrs", "--without-posix-acls" },
                env = { FORCE_UNSAFE_CONFIGURE = "1" },
            },
            exports = { binaries = { "@PREFIX@/bin" } },
        }
        return spec.build(ctx)
    end,
}
