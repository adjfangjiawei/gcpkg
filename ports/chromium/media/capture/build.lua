-- Pure build procedure for chromium/media/capture (//media/capture:capture; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/capture:capture",
            header_dirs = { "media/capture" },
            lib_names = { "media_capture" },
        })
    end,
}
