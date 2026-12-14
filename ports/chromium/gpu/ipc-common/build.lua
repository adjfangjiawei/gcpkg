-- Pure build procedure for chromium/gpu/ipc-common (//gpu/ipc/common:common; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/ipc/common:common",
            header_dirs = { "gpu/ipc/common" },
            lib_names = { "gpu_ipc_common" },
        })
    end,
}
