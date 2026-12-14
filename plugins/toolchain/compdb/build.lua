-- Pure logic build & formal verification for plugins/toolchain/compdb (zero static values in Lua).
local function declared_files(ctx)
    local raw = (ctx.doc and ctx.doc.raw) or ctx.meta or {}
    local p = type(raw.plugin) == "table" and raw.plugin or {}
    if type(p.files) == "table" and #p.files > 0 then return p.files end
    return { p.entry }
end

local function load_facts(ctx)
    if type(ctx.read_yaml) == "function" then
        for _, f in ipairs(declared_files(ctx)) do
            if type(f) == "string" and f:match("%.yaml$") then return ctx.read_yaml(f) or {} end
        end
    end
    return {}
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
            provides = (ctx.doc and ctx.doc.provides) or {},
        }, "ok")
        return { scope = "store", portable = true, plugin_entry = pluginEntry }
    end,
    formal_verify = function(vctx)
        local fv = (load_facts(vctx).formal_verify) or {}
        local norm = vctx.api.normalize({
            directory = fv.sample_dir,
            arguments = { fv.sample_cc, "-c", fv.sample_file },
        })
        vctx.check(type(norm) == "table" and type(norm.file) == "string" and norm.file:find(fv.sample_file, 1, true) ~= nil,
            "compdb.normalize: infers source file from arguments", norm and norm.file)

        local written = vctx.api.write({ norm, norm }, fv.sample_out)
        vctx.check(#written == 1, "compdb.write: deduplicates identical entries", tostring(#written))
        vctx.check(vctx.fs.isfile(fv.sample_out), "compdb.write: writes compile_commands.json", fv.sample_out)

        local ccW, cxxW = vctx.api.setup_wrappers(fv.build_dir, fv.sample_cc, fv.sample_cxx, {})
        vctx.check(vctx.fs.isfile(ccW) and vctx.fs.isfile(cxxW), "compdb.setup_wrappers: generates isolated wrappers", ccW)

        local clangd = vctx.api.write_clangd(fv.build_dir, { fv.sample_dir }, {})
        vctx.check(vctx.fs.isfile(clangd), "compdb.write_clangd: writes .clangd", clangd)
    end,
}
