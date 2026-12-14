local function declared_files(ctx)
    local raw = (ctx.doc and ctx.doc.raw) or ctx.meta or {}
    local p = type(raw.plugin) == "table" and raw.plugin or {}
    if type(p.files) == "table" and #p.files > 0 then return p.files end
    return { p.entry }
end

return {
    resolve_inputs = function(ctx)
        return { port = ctx.port_id, version = ctx.version, files = declared_files(ctx) }
    end,
    build = function(ctx)
        ctx.install_plugin_files(declared_files(ctx))
    end,
    formal_install = function(ctx)
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        ctx.intent.record("plugin.install", pluginEntry, { port = ctx.port_id, version = ctx.version, files = files }, "ok")
        if ctx.sim and ctx.faults and ctx.faults.remote_crash then
            -- Actively verify virtual remote store transport fails closed if remote crashes mid-handshake
            local rem = ctx.sim:first_remote()
            if rem then
                rem:tick_op("ssh_handshake")
                rem:tick_op("ssh_atomic_probe")
            end
        end
        return { scope = "store", portable = true, plugin_entry = pluginEntry }
    end,
}
