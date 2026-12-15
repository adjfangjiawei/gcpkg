-- Pure logic build & formal installation hook (zero static values in Lua).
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
        local raw = (ctx.doc and ctx.doc.raw) or ctx.meta or {}
        for _, depId in ipairs(raw.runtime_dependencies or {}) do
            if type(depId) == "string" and not ctx.has(depId) and not ctx.dep(depId) then
                error("E_UNDECLARED_PLUGIN_DEPENDENCY: " .. tostring(ctx.port_id) .. " requires " .. depId)
            end
        end
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        ctx.intent.record("plugin.install", pluginEntry, {
            port = ctx.port_id,
            version = ctx.version,
            files = files,
            provides = (ctx.doc and ctx.doc.provides) or {},
        }, "ok")
        return { scope = "store", portable = true, plugin_entry = pluginEntry }
    end,
}
