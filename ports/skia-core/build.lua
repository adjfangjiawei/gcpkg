-- skia-core -- atomic skia component port (//:skia).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "skia-core",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic 2D graphics core (SkCanvas, SkPath, SkPaint, SkImage, SkBitmap)",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja", "skcms", "zlib" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//:skia",
            header_dirs = { "include/core" },
            lib_names = { "skia" },
        })
    end,
}
