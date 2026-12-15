local util = require("gcpkg.util")

local function declared_files(ctx)
    local raw = (ctx.doc and ctx.doc.raw) or ctx.meta or {}
    local p = type(raw.plugin) == "table" and raw.plugin or {}
    if type(p.files) == "table" and #p.files > 0 then return p.files end
    return { p.entry or "plugin.lua" }
end

return {
    resolve_inputs = function(ctx)
        return { port = ctx.port_id, version = ctx.version, files = declared_files(ctx), native_src = "src/ws_store_plugin.c" }
    end,
    build = function(ctx)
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
        ctx.install_plugin_files(declared_files(ctx))
    end,
    formal_install = function(ctx)
        local lwsDep = ctx.dep("ports/libwebsockets--warmcat")
        if not lwsDep then
            error("E_UNDECLARED_PLUGIN_DEPENDENCY: plugins/store/websocket requires ports/libwebsockets--warmcat")
        end
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        local ext = (ctx.target_facts and ctx.target_facts.os == "windows") and ".dll" or ((ctx.target_facts and ctx.target_facts.os == "macos") and ".dylib" or ".so")
        ctx.fs.mkdirs(util.join(ctx.prefix, "lib"))
        ctx.fs.write(util.join(ctx.prefix, "lib", "gcpkg_ws_store" .. ext), "VIRTUAL_NATIVE_PLUGIN:gcpkg_ws_store")
        ctx.intent.record("plugin.install", pluginEntry, {
            port = ctx.port_id,
            version = ctx.version,
            files = files,
            native = "gcpkg_ws_store" .. ext,
        }, "ok")
        if ctx.sim and ctx.faults and ctx.faults.remote_crash then
            local rem = ctx.sim:first_remote()
            if rem then
                rem:tick_op("ws_handshake")
                rem:tick_op("ws_rpc_probe")
            end
        end
        return { scope = "store", portable = true, plugin_entry = pluginEntry }
    end,
}
