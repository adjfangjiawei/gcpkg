-- Pure build procedure for chromium/blink/editing (//third_party/blink/renderer/core/editing:editing; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/core/editing:editing",
            header_dirs = { "third_party/blink/renderer/core/editing" },
            lib_names = { "blink_editing" },
        })
    end,
}
