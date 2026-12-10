-- pdfium-suite -- umbrella meta-port composing all atomic pdfium components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "pdfium-suite", version = "main", license = "BSD-3-Clause",
    homepage = "https://pdfium.googlesource.com/pdfium/",
    description = "Modular Chromium PDFium umbrella composing 6 atomic PDFium libraries",
    dependencies = { "pdfium-fxcrt" },
}
