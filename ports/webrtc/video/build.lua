-- webrtc-video -- atomic webrtc component port (//video:video).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//video:video",
            header_dirs = { "video" },
            lib_names = { "webrtc_video" },
        })
    end,
}
