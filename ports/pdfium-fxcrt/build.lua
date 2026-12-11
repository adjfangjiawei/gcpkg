-- pdfium-fxcrt -- atomic pdfium component port (//core/fxcrt:fxcrt).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "pdfium-fxcrt",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://pdfium.googlesource.com/pdfium/",
    description = "PDFium atomic fxcrt strings, streams, spans, and memory runtime",
    source = { url = "https://pdfium.googlesource.com/pdfium/+archive/refs/heads/main.tar.gz", strip = 1 },
    dependencies = { "depot-tools" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//core/fxcrt:fxcrt",
            header_dirs = { "core/fxcrt" },
            lib_names = { "fxcrt" },
        })
    end,
}
