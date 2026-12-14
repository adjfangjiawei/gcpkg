return {
    build = function(ctx)
        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "plugin.lua" },
        })
        return { plugin_entry = "plugin.lua" }
    end,
}
