-- pdfium-fxge -- atomic pdfium component port (//core/fxge:fxge).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "pdfium-fxge",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://pdfium.googlesource.com/pdfium/",
    description = "PDFium atomic 2D vector & font rendering engine",
    source = { url = "https://pdfium.googlesource.com/pdfium/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "depot-tools", "pdfium-fxcrt", "freetype" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//core/fxge:fxge",
            header_dirs = { "core/fxge" },
            lib_names = { "fxge" },
        })
    end,
}
