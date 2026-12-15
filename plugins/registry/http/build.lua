local function declared_files(ctx)
    local raw = (ctx.doc and ctx.doc.raw) or ctx.meta or {}
    local p = type(raw.plugin) == "table" and raw.plugin or {}
    if type(p.files) == "table" and #p.files > 0 then return p.files end
    return { p.entry or "plugin.lua" }
end

return {
    resolve_inputs = function(ctx)
        return { kind = "builtin_plugin", files = declared_files(ctx) }
    end,
    build = function(ctx)
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        return { plugin_entry = files[1] }
    end,
    formal_install = function(ctx)
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        ctx.intent.record("plugin.install", pluginEntry, {
            port = ctx.port_id,
            version = ctx.version,
            files = files,
        }, "ok")
        return { scope = "store", portable = true, plugin_entry = pluginEntry }
    end,
    formal_verify = function(vctx)
        vctx.check(type(vctx.api.list_ports) == "function", "registry.http.list_ports: exported", type(vctx.api.list_ports))
        vctx.check(type(vctx.api.search) == "function", "registry.http.search: exported", type(vctx.api.search))
        vctx.check(type(vctx.api.fetch_features) == "function", "registry.http.fetch_features: exported", type(vctx.api.fetch_features))
        vctx.check(type(vctx.api.materialize) == "function", "registry.http.materialize: exported", type(vctx.api.materialize))
        local okInsec, errInsec = pcall(vctx.api.assert_safe_transport, "http://evil.example.invalid/v1", {})
        vctx.check(not okInsec and tostring(errInsec):find("E_REGISTRY_INSECURE_HTTP", 1, true) ~= nil,
            "registry.http: rejects non-loopback plaintext HTTP", tostring(errInsec))
        local okV6 = pcall(vctx.api.assert_safe_transport, "http://[::1]:8080/v1", {})
        vctx.check(okV6 == true, "registry.http: permits IPv6 loopback http://[::1]", tostring(okV6))
        local okTrav, errTrav = pcall(vctx.api.validate_rel_path, "../../etc/passwd")
        vctx.check(not okTrav and tostring(errTrav):find("E_REGISTRY_PATH_TRAVERSAL", 1, true) ~= nil,
            "registry.http: rejects path traversal", tostring(errTrav))
    end,
}
