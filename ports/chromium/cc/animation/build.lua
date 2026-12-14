-- Pure build procedure for chromium/cc/animation (//cc/animation:animation; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/animation:animation",
            header_dirs = { "cc/animation" },
            lib_names = { "cc_animation" },
        })
    end,
}
