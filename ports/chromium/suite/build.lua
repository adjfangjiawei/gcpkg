-- chromium-suite -- top-level modular Chromium ecosystem umbrella composing 270+ atomic ports.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium/suite",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Modular Chromium ecosystem umbrella (depot-tools, mini-chromium, boringssl, skcms, double-conversion, highway, perfetto, skia, v8, dawn, angle, quiche, webrtc, pdfium, base, mojo, net, ui, cc, viz, gpu, media, blink, components, services, content)",
    dependencies = { "chromium/depot-tools", "chromium/mini-chromium", "double-conversion--google", "skcms--google" },
}
