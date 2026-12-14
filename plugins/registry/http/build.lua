return {
    resolve_inputs = function()
        return { kind = "builtin_plugin", files = { "plugin.lua" } }
    end,
    build = function(ctx)
        ctx.install_plugin_files({ "plugin.lua" })
        return { plugin_entry = "share/gcpkg/plugin.lua" }
    end,
}
