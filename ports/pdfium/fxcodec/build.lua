-- pdfium-fxcodec -- atomic pdfium component port (//core/fxcodec:fxcodec).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//core/fxcodec:fxcodec",
            header_dirs = { "core/fxcodec" },
            lib_names = { "fxcodec" },
        })
    end,
}
