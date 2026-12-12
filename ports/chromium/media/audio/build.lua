-- Pure build procedure for chromium/media/audio (//media/audio:audio; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/audio:audio",
            header_dirs = { "media/audio" },
            lib_names = { "media_audio" },
        })
    end,
}
