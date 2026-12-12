-- Pure build procedure for chromium/base/containers (//base:base; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/containers" },
            lib_names = { "base_containers" },
        })
    end,
}
