-- pdfium-fxcodec -- atomic pdfium component port (//core/fxcodec:fxcodec).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//core/fxcodec:fxcodec",
            header_dirs = { "core/fxcodec" },
            lib_names = { "fxcodec" },
        })
    end,
}
