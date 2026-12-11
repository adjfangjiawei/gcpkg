-- skia-skshaper -- atomic skia component port (//modules/skshaper:skshaper).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "skia-skshaper",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic HarfBuzz/CoreText text shaping module",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja", "skia-core", "skia-skunicode", "harfbuzz" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/skshaper:skshaper",
            header_dirs = { "modules/skshaper/include" },
            lib_names = { "skshaper" },
        })
    end,
}
