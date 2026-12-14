-- Pure logic build & deep formal verification for libc/stdlib runtime ABI axis plugin (zero static values in Lua).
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
        local facts = load_facts(ctx)
        local files = declared_files(ctx)
        ctx.install_plugin_files(files)
        local pluginEntry = (ctx.doc and ctx.doc.plugin and ctx.doc.plugin.entry) or files[1]
        ctx.intent.record("plugin.install", pluginEntry, {
            port = ctx.port_id,
            version = ctx.version,
            runtime = facts.runtime,
            kind = facts.kind,
            files = files,
        }, "ok")
        local ret = { scope = "store", portable = true, plugin_entry = pluginEntry }
        if facts.kind == "stdlib" then
            local rt = ctx.runtime or {}
            ret.provides_runtime = {
                name = facts.runtime,
                max_glibcxx = rt.max_glibcxx,
                max_cxxabi = rt.max_cxxabi,
                cxx11_abi = rt.cxx11_abi,
                libcxx_abi_version = rt.libcxx_abi_version,
                provider = "store",
            }
        end
        return ret
    end,
    formal_verify = function(vctx)
        local facts = load_facts(vctx)
        local axis = vctx.plugin.abi_axes and vctx.plugin.abi_axes[1]
        vctx.check(type(axis) == "table", "runtime.axis: exported", type(axis))
        vctx.check(type(facts.runtime) == "string" and facts.runtime ~= "", "runtime.facts: declares runtime name", facts.runtime)
        local probed = axis.probe_host(nil, {})
        vctx.check(type(probed) == "table", "runtime.probe_host: returns table", type(probed))
        local slot = axis.slot_key_part({})
        vctx.check(type(slot) == "string" and slot ~= "", "runtime.slot_key_part: non-empty", slot)
        local keyField = (facts.kind == "stdlib") and "stdlib" or "libc"
        local bad = axis.compare_host({ [keyField] = "incompatible_runtime_probe" }, probed)
        vctx.check(type(bad) == "table" and #bad > 0, "runtime.compare_host: catches mismatched runtime", tostring(#(bad or {})))
    end,
}
