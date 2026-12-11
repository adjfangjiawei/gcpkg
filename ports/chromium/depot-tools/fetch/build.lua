-- depot-tools-fetch -- atomic Chromium depot_tools entrypoint port (reuses depot-tools with zero duplication).
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium/depot-tools/fetch",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://chromium.googlesource.com/chromium/tools/depot_tools",
    description = "Chromium/V8/Skia/WebRTC/PDFium/ANGLE repository bootstrap tool",
    dependencies = { "chromium/depot-tools" },
}
