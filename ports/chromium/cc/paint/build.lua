-- Pure build procedure for chromium/cc/paint (//cc/paint:paint; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/paint:paint",
            header_dirs = { "cc/paint" },
            lib_names = { "cc_paint" },
        })
    end,
}
