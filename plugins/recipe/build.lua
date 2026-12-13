return {
    build = function(ctx)
        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "share/gcpkg/plugin.lua" },
            { src = "atomic.lua", dst = "share/gcpkg/atomic.lua" },
            { src = "options.lua", dst = "share/gcpkg/options.lua" },
        })
        return { plugin_entry = "share/gcpkg/plugin.lua" }
    end,
}
