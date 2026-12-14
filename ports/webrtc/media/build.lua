-- webrtc-media -- atomic webrtc component port (//media:rtc_media).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media:rtc_media",
            header_dirs = { "media" },
            lib_names = { "webrtc_media" },
        })
    end,
}
