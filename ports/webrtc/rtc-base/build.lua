-- webrtc-rtc-base -- atomic webrtc component port (//rtc_base:rtc_base).
return {
    name = "webrtc/rtc-base",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://webrtc.org",
    description = "WebRTC atomic rtc_base threading, sockets, logging, and crypto primitives",
    source = { url = "https://webrtc.googlesource.com/src/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "chromium/build-rules", "chromium/depot-tools", "abseil" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//rtc_base:rtc_base",
            header_dirs = { "rtc_base" },
            lib_names = { "rtc_base" },
        })
    end,
}
