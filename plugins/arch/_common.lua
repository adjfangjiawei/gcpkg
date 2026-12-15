-- Pure logic build & deep formal verification for CPU architecture factor plugin (zero static values in Lua).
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
            arch = facts.arch,
            bits = facts.bits,
            endian = facts.endian,
            files = files,
        }, "ok")
        return { scope = "store", portable = true, plugin_entry = pluginEntry }
    end,
    formal_verify = function(vctx)
        local facts = load_facts(vctx)
        local axis = vctx.plugin.abi_axes and vctx.plugin.abi_axes[1]
        vctx.check(type(axis) == "table", "arch.axis: exported", type(axis))
        local probed = axis.probe_host(nil, {})
        vctx.check(type(probed) == "table" and probed.arch == facts.arch, "arch.probe_host: matches facts.arch", probed and probed.arch)
        vctx.check(probed.bits == facts.bits, "arch.probe_host: matches facts.bits", probed and probed.bits)
        if type(vctx.api.compiler_flags) == "function" then
            local fl = vctx.api.compiler_flags(facts.default_isa)
            vctx.check(type(fl) == "table", "arch.compiler_flags: returns flag table", type(fl))
        end
        local d = axis.compare_host({ arch = "incompatible_arch_probe" }, probed)
        vctx.check(type(d) == "table" and #d > 0, "arch.compare_host: rejects mismatched architecture", tostring(#(d or {})))
    end,
}
