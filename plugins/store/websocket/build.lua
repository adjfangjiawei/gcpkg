return {
    build = function(ctx)
        local util = require("gcpkg.util")
        local lwsDep = ctx.dep("ports/libwebsockets--warmcat")
        ctx.compile_native_plugin({
            name = "gcpkg_ws_store",
            sources = { util.join(ctx.port_dir, "src", "ws_store_plugin.c") },
            includes = lwsDep and lwsDep.includes or {},
            libdirs = lwsDep and lwsDep.libdirs or {},
            libs = lwsDep and lwsDep.libs or { "websockets" },
            abi_mode = "gcpkg_vtable",
            symbol = "gcpkg_plugin_entry",
            thread_safe = true,
            isolation = "subprocess",
        })
        ctx.install_plugin_files({
            { src = "plugin.lua", dst = "plugin.lua" },
        })
    end,
}
