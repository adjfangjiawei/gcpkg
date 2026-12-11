-- webrtc-pc -- atomic webrtc component port (//pc:peerconnection).
return {
    name = "webrtc/pc",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://webrtc.org",
    description = "WebRTC atomic PeerConnection SDP/DataChannel orchestrator",
    source = { url = "https://webrtc.googlesource.com/src/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "chromium/build-rules", "chromium/depot-tools", "webrtc/p2p", "webrtc/media", "usrsctp--sctplab" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//pc:peerconnection",
            header_dirs = { "pc" },
            lib_names = { "webrtc_pc" },
        })
    end,
}
