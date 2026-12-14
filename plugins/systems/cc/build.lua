-- Pure logic build & deep formal verification for plugins/systems/cc (zero static values in Lua).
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
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        return { plugin_entry = pluginEntry }
    end,
    formal_install = function(ctx)
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local cc = tc.compiler("cc")
        local cxx = tc.compiler("cxx")
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        ctx.intent.record("plugin.install", pluginEntry, {
            port = ctx.port_id,
            version = ctx.version,
            files = files,
            cc = cc,
            cxx = cxx,
        }, "ok")
        return { scope = "store", portable = true, plugin_entry = pluginEntry }
    end,
    formal_verify = function(vctx)
        local recorded = {}
        local fakeSrc = "/__gcpkg_sim__/verify/cc/a.c"
        local fakeOut = "/__gcpkg_sim__/verify/cc/liba.a"
        vctx.fs.write(fakeSrc, "int gcpkg_cc_probe(void) { return 0; }\n")
        vctx.set_exec_handler(function(argv)
            recorded[#recorded + 1] = argv
            return 0
        end)
        local out = vctx.api.static_lib({
            sources = { fakeSrc },
            output = fakeOut,
            cwd = "/__gcpkg_sim__/verify/cc",
            build_dir = "/__gcpkg_sim__/verify/cc/build",
            std = "c11",
            pic = true,
            ar = "/__gcpkg_sim__/bin/ar",
        })
        vctx.check(out == fakeOut and #recorded == 2,
            "cc.static_lib: invokes compiler then archiver", tostring(#recorded))
    end,
}
