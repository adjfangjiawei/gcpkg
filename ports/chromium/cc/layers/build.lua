-- Pure build procedure for chromium/cc/layers (//cc/layers:layers; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/layers:layers",
            header_dirs = { "cc/layers" },
            lib_names = { "cc_layers" },
        })
    end,
}
