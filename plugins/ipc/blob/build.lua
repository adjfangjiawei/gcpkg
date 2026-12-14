return {
    build = function(ctx)
        ctx.install_plugin_files({ "plugin.lua" })
        return { plugin_entry = "plugin.lua" }
    end,
}
