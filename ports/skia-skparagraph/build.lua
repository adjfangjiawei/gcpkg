-- skia-skparagraph -- atomic skia component port (//modules/skparagraph:skparagraph).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "skia-skparagraph",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic rich multi-style paragraph layout engine",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja", "skia-skshaper", "skia-skunicode" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/skparagraph:skparagraph",
            header_dirs = { "modules/skparagraph/include" },
            lib_names = { "skparagraph" },
        })
    end,
}
