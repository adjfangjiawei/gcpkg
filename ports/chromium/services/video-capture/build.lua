-- Pure build procedure for chromium/services/video-capture (//services/video_capture:video_capture; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/video_capture:video_capture",
            header_dirs = { "services/video_capture" },
            lib_names = { "service_video_capture" },
        })
    end,
}
