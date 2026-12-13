return {
    build = function(ctx)
        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "share/gcpkg/plugin.lua" },
            { src = "use.lua", dst = "share/gcpkg/use.lua" },
        })
        return {
            plugin_entry = "share/gcpkg/plugin.lua",
            use_entry = "share/gcpkg/use.lua",
        }
    end,
}
