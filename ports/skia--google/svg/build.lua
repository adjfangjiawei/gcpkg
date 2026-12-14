-- skia-svg -- atomic skia component port (//modules/svg:svg).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/svg:svg",
            header_dirs = { "modules/svg/include" },
            lib_names = { "svg" },
        })
    end,
}
