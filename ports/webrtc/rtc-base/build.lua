-- webrtc-rtc-base -- atomic webrtc component port (//rtc_base:rtc_base).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//rtc_base:rtc_base",
            header_dirs = { "rtc_base" },
            lib_names = { "rtc_base" },
        })
    end,
}
