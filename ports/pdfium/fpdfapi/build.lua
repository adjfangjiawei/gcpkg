-- pdfium-fpdfapi -- atomic pdfium component port (//core/fpdfapi:fpdfapi).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//core/fpdfapi:fpdfapi",
            header_dirs = { "core/fpdfapi" },
            lib_names = { "fpdfapi" },
        })
    end,
}
