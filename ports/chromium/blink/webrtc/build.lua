-- Pure build procedure for chromium/blink/webrtc (//third_party/blink/renderer/modules/peerconnection:peerconnection; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/modules/peerconnection:peerconnection",
            header_dirs = { "third_party/blink/renderer/modules/peerconnection" },
            lib_names = { "blink_webrtc" },
        })
    end,
}
