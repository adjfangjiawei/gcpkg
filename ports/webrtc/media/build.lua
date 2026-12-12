-- webrtc-media -- atomic webrtc component port (//media:rtc_media).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media:rtc_media",
            header_dirs = { "media" },
            lib_names = { "webrtc_media" },
        })
    end,
}
