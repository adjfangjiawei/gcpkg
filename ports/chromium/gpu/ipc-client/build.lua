-- Pure build procedure for chromium/gpu/ipc-client (//gpu/ipc/client:client; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/ipc/client:client",
            header_dirs = { "gpu/ipc/client" },
            lib_names = { "gpu_ipc_client" },
        })
    end,
}
