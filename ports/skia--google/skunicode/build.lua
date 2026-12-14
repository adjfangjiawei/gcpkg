-- skia-skunicode -- atomic skia component port (//modules/skunicode:skunicode).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/skunicode:skunicode",
            header_dirs = { "modules/skunicode/include" },
            lib_names = { "skunicode" },
        })
    end,
}
