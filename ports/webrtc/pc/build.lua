-- webrtc-pc -- atomic webrtc component port (//pc:peerconnection).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//pc:peerconnection",
            header_dirs = { "pc" },
            lib_names = { "webrtc_pc" },
        })
    end,
}
