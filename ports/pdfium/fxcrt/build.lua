-- pdfium-fxcrt -- atomic pdfium component port (//core/fxcrt:fxcrt).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//core/fxcrt:fxcrt",
            header_dirs = { "core/fxcrt" },
            lib_names = { "fxcrt" },
        })
    end,
}
