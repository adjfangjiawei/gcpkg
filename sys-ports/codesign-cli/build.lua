return {
    build = function(ctx)
        local ext = ctx.use("plugins/channels/external")
        return ext.bind_external(ctx, {
            binaries = { "codesign", "install_name_tool", "otool" },
            search_dirs = { "/usr/bin" },
        })
    end,
}
