-- Pure build procedure for chromium/media/muxers (//media/muxers:muxers; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/muxers:muxers",
            header_dirs = { "media/muxers" },
            lib_names = { "media_muxers" },
        })
    end,
}
