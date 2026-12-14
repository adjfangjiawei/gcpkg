-- Pure logic build & deep formal verification for compiler driver plugin (zero static values in Lua).
local util = require("gcpkg.util")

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

local function resolve_backing_bin(ctx, dep, cands)
    if not dep then return nil end
    if type(dep.bin_map) == "table" then
        for _, n in ipairs(cands or {}) do
            if dep.bin_map[n] then return dep.bin_map[n] end
        end
    end
    if dep.prefix then
        for _, n in ipairs(cands or {}) do
            local p = util.join(dep.prefix, "bin", n)
            if ctx.fs.isfile(p) then return p end
        end
    end
    return nil
end

return {
    resolve_inputs = function(ctx)
        return { port = ctx.port_id, version = ctx.version, files = declared_files(ctx) }
    end,
    build = function(ctx)
        ctx.install_plugin_files(declared_files(ctx))
    end,
    formal_install = function(ctx)
        local facts = load_facts(ctx)
        local backingId = facts.backing_port
        local dep = backingId and ctx.dep(backingId) or nil
        if not dep then
            error("E_UNDECLARED_PLUGIN_DEPENDENCY: " .. tostring(ctx.port_id) .. " requires installed " .. tostring(backingId))
        end
        local ccBin = resolve_backing_bin(ctx, dep, facts.cc_candidates)
        if not ccBin then
            error("E_HOST_TOOL_FORBIDDEN: backing compiler missing from installed " .. tostring(backingId))
        end
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        ctx.intent.record("plugin.install", pluginEntry, {
            port = ctx.port_id,
            version = ctx.version,
            driver = facts.name,
            backing_port = backingId,
            cc = ccBin,
            files = files,
        }, "ok")
        return { scope = "store", portable = true, plugin_entry = pluginEntry }
    end,
    formal_verify = function(vctx)
        local facts = load_facts(vctx)
        local fv = facts.formal_verify or {}
        local cc = vctx.api.compiler("cc")
        local cxx = vctx.api.compiler("cxx")
        vctx.check(type(cc) == "string" and cc ~= "", "driver.compiler(cc): grounded binary", cc)
        vctx.check(type(cxx) == "string" and cxx ~= "", "driver.compiler(cxx): grounded binary", cxx)
        if fv.std_c_in then
            vctx.check(vctx.api.std_flag("c", fv.std_c_in) == fv.std_c_expect, "driver.std_flag(c)", vctx.api.std_flag("c", fv.std_c_in))
        end
        if fv.std_cxx_in then
            vctx.check(vctx.api.std_flag("cxx", fv.std_cxx_in) == fv.std_cxx_expect, "driver.std_flag(cxx)", vctx.api.std_flag("cxx", fv.std_cxx_in))
        end
        if fv.bt_in then
            local btf = vctx.api.build_type_flags(fv.bt_in)
            vctx.check(type(btf) == "table" and btf[1] == fv.bt_expect_first, "driver.build_type_flags", btf and btf[1])
        end
        local cf = vctx.api.compile_flags(nil, {})
        vctx.check(type(cf) == "table", "driver.compile_flags: returns table", type(cf))
    end,
}
