-- webrtc-api -- atomic webrtc component port (//api:libjingle_peerconnection_api).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//api:libjingle_peerconnection_api",
            header_dirs = { "api" },
            lib_names = { "webrtc_api" },
        })
    end,
}
