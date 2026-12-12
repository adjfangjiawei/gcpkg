-- Pure build procedure for chromium/media/midi (//media/midi:midi; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/midi:midi",
            header_dirs = { "media/midi" },
            lib_names = { "midi" },
        })
    end,
}
