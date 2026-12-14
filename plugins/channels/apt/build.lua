-- Pure logic build & formal verification for OS package-manager channel plugin (zero static values in Lua).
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
        ctx.intent.record("plugin.install", pluginEntry, {
            port = ctx.port_id,
            version = ctx.version,
            files = files,
        }, "ok")
        return { scope = "store", portable = true, plugin_entry = pluginEntry }
    end,
    formal_verify = function(vctx)
        vctx.check(type(vctx.api.install) == "function", "channel.install: exported", type(vctx.api.install))
        vctx.check(type(vctx.api.query) == "function", "channel.query: exported", type(vctx.api.query))
        vctx.check(type(vctx.api.probe_binding) == "function", "channel.probe_binding: exported", type(vctx.api.probe_binding))
        vctx.check(type(vctx.api.uninstall_host_pkgs) == "function", "channel.uninstall_host_pkgs: exported", type(vctx.api.uninstall_host_pkgs))
        local okBad, _ = pcall(vctx.api.install, { allow_host_install = false }, "--invalid-flag")
        vctx.check(not okBad, "channel.install: rejects flag-injection package name", tostring(okBad))
        vctx.check(type(vctx.api.render_deb822_sources) == "function", "channel.render_deb822_sources: exported", type(vctx.api.render_deb822_sources))
        local debTxt, suite = vctx.api.render_deb822_sources({
            base_url = "https://apt.llvm.org",
            major = "23",
            suite_prefix = "llvm-toolchain",
            keyring_path = "/__gcpkg_sim__/apt.llvm.org.asc",
        }, "noble")
        vctx.check(suite == "llvm-toolchain-noble-23" and debTxt:find("URIs: https://apt.llvm.org/noble/", 1, true) ~= nil,
            "channel.render_deb822_sources: renders official apt.llvm.org DEB822 stanza", tostring(suite))
    end,
}
