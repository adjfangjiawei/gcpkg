-- pdfium-fpdfsdk -- atomic pdfium component port (//fpdfsdk:fpdfsdk).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//fpdfsdk:fpdfsdk",
            header_dirs = { "public" },
            lib_names = { "pdfium" },
        })
    end,
}
