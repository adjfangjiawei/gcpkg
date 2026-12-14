-- Pure build procedure for chromium/blink/frame (//third_party/blink/renderer/core/frame:frame; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/core/frame:frame",
            header_dirs = { "third_party/blink/renderer/core/frame" },
            lib_names = { "blink_frame" },
        })
    end,
}
