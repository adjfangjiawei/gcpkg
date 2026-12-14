return {
    build = function(ctx)
        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "plugin.lua" },
            { src = "facts.yaml", dst = "share/gcpkg/facts.yaml" },
        })
    end,
    formal_install = function(ctx)
        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "plugin.lua" },
            { src = "facts.yaml", dst = "share/gcpkg/facts.yaml" },
        })
        ctx.record_effect("formal.plugin_install", { plugin = "plugins/store/ssh", protocol = "ssh" })
        if ctx.sim and ctx.faults and ctx.faults.remote_crash then
            -- Actively verify virtual remote store transport fails closed if remote crashes mid-handshake
            local rem = ctx.sim:remote("remote-gpu-cuda")
            if rem then
                rem:tick_op("ssh_handshake")
                rem:tick_op("ssh_atomic_probe")
            end
        end
        return { plugin_protocol = "ssh" }
    end,
}
