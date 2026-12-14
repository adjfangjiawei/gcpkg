-- Pure build procedure for chromium/ui/gfx/color-space (//ui/gfx:color_space; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gfx:color_space",
            header_dirs = { "ui/gfx" },
            lib_names = { "color_space" },
        })
    end,
}
