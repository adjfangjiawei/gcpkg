return {
    build = function(ctx)
        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "share/gcpkg/plugin.lua" },
            { src = "templates.yaml", dst = "share/gcpkg/templates.yaml" },
        })
        return { plugin_entry = "share/gcpkg/plugin.lua" }
    end,
}
