return {
    build = function(ctx)
        local libs = (ctx.target_facts and ctx.target_facts.os == "linux") and { "util" } or {}
        ctx.compile_native_plugin({
            sources = { "src/pty_plugin.c" },
            symbol = "gcpkg_plugin_init_pty",
            libs = libs,
            abi_mode = "gcpkg_vtable",
            isolation = "subprocess",
        })
        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "share/gcpkg/plugin.lua" },
        })
        return { plugin_entry = "share/gcpkg/plugin.lua" }
    end,
}
