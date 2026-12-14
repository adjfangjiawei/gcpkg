-- Pure build procedure for chromium/cc/raster (//cc/raster:raster; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/raster:raster",
            header_dirs = { "cc/raster" },
            lib_names = { "cc_raster" },
        })
    end,
}
