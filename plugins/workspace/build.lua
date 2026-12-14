return {
    build = function(ctx)
        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "plugin.lua" },
            { src = "templates.yaml", dst = "templates.yaml" },
        })
        return { plugin_entry = "plugin.lua" }
    end,
}
