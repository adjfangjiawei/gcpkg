-- webrtc-pc -- atomic webrtc component port (//pc:peerconnection).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//pc:peerconnection",
            header_dirs = { "pc" },
            lib_names = { "webrtc_pc" },
        })
    end,
}
