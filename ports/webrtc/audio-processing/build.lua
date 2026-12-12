-- webrtc-audio-processing -- atomic webrtc component port (//modules/audio_processing:audio_processing).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/audio_processing:audio_processing",
            header_dirs = { "modules/audio_processing" },
            lib_names = { "webrtc_apm" },
        })
    end,
}
