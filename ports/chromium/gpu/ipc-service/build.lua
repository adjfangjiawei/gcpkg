-- Pure build procedure for chromium/gpu/ipc-service (//gpu/ipc/service:service; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/ipc/service:service",
            header_dirs = { "gpu/ipc/service" },
            lib_names = { "gpu_ipc_service" },
        })
    end,
}
