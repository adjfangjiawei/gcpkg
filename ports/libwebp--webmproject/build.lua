-- libwebp 1.5.0 -- umbrella composing atomic libwebp-suite components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "libwebp--webmproject", version = "1.5.0", license = "BSD-3-Clause",
    homepage = "https://developers.google.com/speed/webp",
    description = "Modular libwebp umbrella composing atomic sharpyuv, webp, webpdemux, and webpmux",
    dependencies = { "libwebp-sharpyuv--webmproject", "libwebp-core--webmproject", "libwebp-demux--webmproject", "libwebp-mux--webmproject" },
}
