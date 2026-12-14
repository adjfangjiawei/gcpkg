return {
    build = function(ctx)
        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "plugin.lua" },
            { src = "no_probe.yaml", dst = "no_probe.yaml" },
        })
        return { plugin_entry = "plugin.lua" }
    end,
}
