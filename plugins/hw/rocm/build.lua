return {
    build = function(ctx)
        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "plugin.lua" },
            { src = "facts.yaml", dst = "share/gcpkg/facts.yaml" },
        })
    end,
}
