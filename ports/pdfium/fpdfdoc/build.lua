-- pdfium-fpdfdoc -- atomic pdfium component port (//core/fpdfdoc:fpdfdoc).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//core/fpdfdoc:fpdfdoc",
            header_dirs = { "core/fpdfdoc" },
            lib_names = { "fpdfdoc" },
        })
    end,
}
