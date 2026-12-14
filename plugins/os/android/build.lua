-- Pure logic build & deep formal verification for OS factor plugin (zero static values in Lua).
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

local function has_diag(diags, code)
    for _, d in ipairs(diags or {}) do
        if type(d) == "table" and d.code == code then return true end
    end
    return false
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
            if type(depId) == "string" and not ctx.dep(depId) then
                error("E_UNDECLARED_PLUGIN_DEPENDENCY: " .. tostring(ctx.port_id) .. " requires " .. depId)
            end
        end
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        local facts = load_facts(ctx)
        ctx.intent.record("plugin.install", pluginEntry, {
            port = ctx.port_id,
            version = ctx.version,
            os = facts.os,
            binfmt = facts.binfmt,
            files = files,
        }, "ok")
        return { scope = "store", portable = true, plugin_entry = pluginEntry }
    end,
    formal_verify = function(vctx)
        local facts = load_facts(vctx)
        local fv = facts.formal_verify or {}
        local axis = vctx.plugin.abi_axes and vctx.plugin.abi_axes[1]
        vctx.check(type(axis) == "table", "os.axis: exported", type(axis))
        local probed = axis.probe_host(nil, {})
        vctx.check(type(probed) == "table" and probed.os == facts.os, "os.probe_host: matches facts.os", probed and probed.os)
        vctx.check(probed.binfmt == facts.binfmt, "os.probe_host: matches facts.binfmt", probed and probed.binfmt)
        if fv.valid_macros then
            local okM, errM = vctx.api.verify_macros(fv.valid_macros)
            vctx.check(okM == true, "os.verify_macros: accepts valid target macros", errM)
        end
        if fv.invalid_macros then
            local okBad = vctx.api.verify_macros(fv.invalid_macros)
            vctx.check(okBad == false, "os.verify_macros: rejects mismatched target macros", tostring(okBad))
        end
        if fv.compare_wrong_os then
            local d = axis.compare_host(fv.compare_wrong_os.art, fv.compare_wrong_os.host)
            vctx.check(has_diag(d, fv.compare_wrong_os.expect_code), "os.compare_host: catches wrong OS", fv.compare_wrong_os.expect_code)
        end
        if fv.compare_mismatch then
            local d = axis.compare_host(fv.compare_mismatch.art, fv.compare_mismatch.host)
            vctx.check(has_diag(d, fv.compare_mismatch.expect_code), "os.compare_host: catches ABI mismatch", fv.compare_mismatch.expect_code)
        end
        local rp = vctx.api.rpath_flags()
        vctx.check(type(rp) == "table", "os.rpath_flags: returns flag list", type(rp))
    end,
}
