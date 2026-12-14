return {
    build = function(ctx)
        ctx.install_plugin_files({ "plugin.lua", "atomic.lua", "options.lua" })
        return { plugin_entry = "share/gcpkg/plugin.lua" }
    end,
}
