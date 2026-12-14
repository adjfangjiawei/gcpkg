-- skia-skottie -- atomic skia component port (//modules/skottie:skottie).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/skottie:skottie",
            header_dirs = { "modules/skottie/include" },
            lib_names = { "skottie" },
        })
    end,
}
