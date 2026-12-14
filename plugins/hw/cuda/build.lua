-- Pure logic build & deep formal verification for plugins/hw/cuda (zero static values in Lua).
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
            hw = facts.hw,
            files = files,
        }, "ok")
        return { scope = "store", portable = true, plugin_entry = pluginEntry }
    end,
    formal_verify = function(vctx)
        local facts = load_facts(vctx)
        local axis = vctx.plugin.abi_axes and vctx.plugin.abi_axes[1]
        vctx.check(type(axis) == "table", "hw.cuda: exports abi_axis", type(axis))
        local fspec = facts.formal_faults and facts.formal_faults.gpu_driver_missing
        if fspec and vctx.plugin.formal_abi_verifier then
            local gpuRem = vctx.sim:remote(fspec.gpu_remote)
            local noGpuRem = vctx.sim:remote(fspec.no_gpu_remote)
            local okGpu = #(vctx.plugin.formal_abi_verifier(fspec.probe_abi, gpuRem)) == 0
            local ngDiags = vctx.plugin.formal_abi_verifier(fspec.probe_abi, noGpuRem)
            vctx.check(okGpu, "hw.cuda: GPU remote satisfies CUDA requirement", fspec.gpu_remote)
            vctx.check(#ngDiags > 0 and ngDiags[1].code == "E_GPU_DRIVER_MISSING",
                "hw.cuda: GPU-less remote rejected with E_GPU_DRIVER_MISSING", ngDiags[1] and ngDiags[1].code)
        end
    end,
}
