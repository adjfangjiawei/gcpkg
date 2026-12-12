-- webrtc-p2p -- atomic webrtc component port (//p2p:rtc_p2p).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//p2p:rtc_p2p",
            header_dirs = { "p2p" },
            lib_names = { "webrtc_p2p" },
        })
    end,
}
