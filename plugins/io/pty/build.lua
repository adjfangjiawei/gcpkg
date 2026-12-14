return {
    build = function(ctx)
        local targetOs = ctx.target_facts and ctx.target_facts.os
        local libs = (targetOs == "linux" or targetOs == "freebsd") and { "util" } or {}
        ctx.compile_native_plugin({
            sources = { "src/pty_plugin.c" },
            symbol = "gcpkg_plugin_init_pty",
            libs = libs,
            abi_mode = "gcpkg_vtable",
            isolation = "subprocess",
        })
        ctx.install_plugin_files({ "plugin.lua" })
        return { plugin_entry = "share/gcpkg/plugin.lua" }
    end,
}
