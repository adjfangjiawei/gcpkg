-- webrtc-rtp-rtcp -- atomic webrtc component port (//modules/rtp_rtcp:rtp_rtcp).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/rtp_rtcp:rtp_rtcp",
            header_dirs = { "modules/rtp_rtcp" },
            lib_names = { "webrtc_rtp_rtcp" },
        })
    end,
}
