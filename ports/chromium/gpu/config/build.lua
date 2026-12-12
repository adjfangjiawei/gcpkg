-- Pure build procedure for chromium/gpu/config (//gpu/config:config; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/config:config",
            header_dirs = { "gpu/config" },
            lib_names = { "gpu_config" },
        })
    end,
}
