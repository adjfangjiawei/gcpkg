local function declared_files(ctx)
    local raw = (ctx.doc and ctx.doc.raw) or ctx.meta or {}
    local p = type(raw.plugin) == "table" and raw.plugin or {}
    if type(p.files) == "table" and #p.files > 0 then return p.files end
    return { p.entry }
end

return {
    build = function(ctx)
        ctx.install_plugin_files(declared_files(ctx))
    end,
    formal_install = function(ctx)
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        ctx.intent.record("plugin.install", files[1], { port = ctx.port_id, version = ctx.version, files = files }, "ok")
        return { scope = "store", portable = true, plugin_entry = files[1] }
    end,
}
