return {
    build = function(ctx)
        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "share/gcpkg/plugin.lua" },
            { src = "no_probe.yaml", dst = "share/gcpkg/no_probe.yaml" },
        })
        return { plugin_entry = "share/gcpkg/plugin.lua" }
    end,
}
