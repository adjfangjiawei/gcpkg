-- pdfium-fpdfdoc -- atomic pdfium component port (//core/fpdfdoc:fpdfdoc).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "pdfium-fpdfdoc",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://pdfium.googlesource.com/pdfium/",
    description = "PDFium atomic PDF annotations, bookmarks, AcroForm, and links",
    source = { url = "https://pdfium.googlesource.com/pdfium/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "depot-tools", "pdfium-fpdfapi" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//core/fpdfdoc:fpdfdoc",
            header_dirs = { "core/fpdfdoc" },
            lib_names = { "fpdfdoc" },
        })
    end,
}
