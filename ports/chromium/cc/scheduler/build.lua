-- Pure build procedure for chromium/cc/scheduler (//cc/scheduler:scheduler; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/scheduler:scheduler",
            header_dirs = { "cc/scheduler" },
            lib_names = { "cc_scheduler" },
        })
    end,
}
