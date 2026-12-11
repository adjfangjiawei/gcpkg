-- pdfium-fpdfapi -- atomic pdfium component port (//core/fpdfapi:fpdfapi).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "pdfium-fpdfapi",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://pdfium.googlesource.com/pdfium/",
    description = "PDFium atomic PDF syntax parser, page tree, and content renderer",
    source = { url = "https://pdfium.googlesource.com/pdfium/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "depot-tools", "pdfium-fxge", "pdfium-fxcodec" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//core/fpdfapi:fpdfapi",
            header_dirs = { "core/fpdfapi" },
            lib_names = { "fpdfapi" },
        })
    end,
}
