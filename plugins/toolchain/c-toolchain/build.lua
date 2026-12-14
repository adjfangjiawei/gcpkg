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
        local rt = ctx.runtime or {}
        ctx.record_effect("formal.plugin_install", {
            plugin = "plugins/toolchain/c-toolchain",
            os = rt.os, arch = rt.arch, libc = rt.libc, stdlib = rt.stdlib,
        })
        return { toolchain = "c-toolchain", target_stdlib = rt.stdlib }
    end,
}
