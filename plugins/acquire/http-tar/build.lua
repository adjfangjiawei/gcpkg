return {
    build = function(ctx)
        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "plugin.lua" },
        })
    end,
    formal_install = function(ctx)
        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "plugin.lua" },
        })
        ctx.record_effect("formal.plugin_install", { plugin = "plugins/acquire/http-tar", capability = "@acquire" })
        if ctx.sim and ctx.faults and ctx.faults.network_down then
            ctx.sim:fetch_source("https://registry.virtual/archive.tar.gz", nil, { cached = false })
        end
        return { capability = "@acquire" }
    end,
}
