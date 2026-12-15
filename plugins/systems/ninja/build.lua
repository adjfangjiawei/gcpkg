-- Pure logic build & formal verification for plugins/systems/ninja (zero static values in Lua).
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
        return { port = ctx.port_id, version = ctx.version, files = declared_files(ctx), locked = true }
    end,
    build = function(ctx)
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local entry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        return { plugin_entry = entry }
    end,
    formal_install = function(ctx)
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local entry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        ctx.intent.record("plugin.install", entry, {
            port = ctx.port_id,
            version = ctx.version,
            files = files,
            provides = (ctx.doc and ctx.doc.provides) or {},
        }, "ok")
        return { scope = "store", portable = true, plugin_entry = entry }
    end,
    formal_verify = function(vctx)
        local fv = (load_facts(vctx).formal_verify) or {}
        local res = vctx.api.generate_ninja({
            root_dir = fv.root_dir,
            build_dir = fv.build_dir,
            install_prefix = fv.install_prefix,
            targets = fv.sample_targets or {},
            target_facts = vctx.target_facts,
        }, {
            cc = fv.sample_cc,
            cxx = fv.sample_cxx,
            ar = fv.sample_ar,
            write_root_compdb = true,
            write_clangd = true,
        })
        vctx.check(type(res) == "table" and vctx.fs.isfile(res.build_ninja),
            "ninja.generate_ninja: emits build.ninja", res and res.build_ninja)
        local ninjaTxt = vctx.fs.read(res.build_ninja) or ""
        vctx.check(ninjaTxt:find("ninja_required_version", 1, true) ~= nil
            and ninjaTxt:find("rule cc", 1, true) ~= nil
            and ninjaTxt:find("rule cxx", 1, true) ~= nil
            and ninjaTxt:find("rule ar", 1, true) ~= nil
            and ninjaTxt:find("rule link_exe", 1, true) ~= nil
            and ninjaTxt:find("build install: phony", 1, true) ~= nil,
            "ninja.generate_ninja: build.ninja contains required rules & install phony")
        vctx.check(vctx.fs.isfile(res.compdb) and vctx.fs.isfile(res.root_compdb) and res.compdb_count == 2,
            "ninja.generate_ninja: emits configure-time compile_commands.json for all 2 TUs with 0 compilation",
            "count=" .. tostring(res.compdb_count))
        vctx.check(vctx.fs.isfile(res.clangd), "ninja.generate_ninja: emits .clangd IDE config", res.clangd)
    end,
}
