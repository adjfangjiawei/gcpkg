-- pdfium-fpdfsdk -- atomic pdfium component port (//fpdfsdk:fpdfsdk).
return {
    name = "pdfium/fpdfsdk",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://pdfium.googlesource.com/pdfium/",
    description = "PDFium atomic public C API library (FPDF_LoadDocument / FPDF_RenderPage)",
    source = { url = "https://pdfium.googlesource.com/pdfium/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "chromium/build-rules", "chromium/depot-tools", "pdfium/fpdfdoc" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//fpdfsdk:fpdfsdk",
            header_dirs = { "public" },
            lib_names = { "pdfium" },
        })
    end,
}
