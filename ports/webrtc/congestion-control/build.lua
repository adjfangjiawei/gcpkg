-- webrtc-congestion-control -- atomic webrtc component port (//modules/congestion_controller:congestion_controller).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/congestion_controller:congestion_controller",
            header_dirs = { "modules/congestion_controller" },
            lib_names = { "webrtc_cc" },
        })
    end,
}
