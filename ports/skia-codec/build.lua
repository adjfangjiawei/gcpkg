-- skia-codec -- atomic skia component port (//:skia).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "skia-codec",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic image codec decoders (PNG, JPEG, WebP, GIF, BMP, ICO)",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja", "skia-core", "libpng", "libjpeg-turbo", "libwebp" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//:skia",
            header_dirs = { "include/codec" },
            lib_names = { "skia_codec" },
        })
    end,
}
