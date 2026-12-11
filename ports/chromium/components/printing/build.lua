-- chromium-components-printing -- fine-grained atomic Chromium component (//components/printing:printing).
return {
    name = "chromium/components/printing",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/printing: PDF/Skia print preview & CUPS/IPP print backend",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "skia--google/pdf", "pdfium/fpdfsdk" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/printing:printing",
            header_dirs = { "components/printing" },
            lib_names = { "printing" },
        })
    end,
}
