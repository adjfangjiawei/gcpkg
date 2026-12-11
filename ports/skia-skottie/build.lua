-- skia-skottie -- atomic skia component port (//modules/skottie:skottie).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "skia-skottie",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic Lottie JSON vector animation player",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja", "skia-core", "skia-skshaper" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/skottie:skottie",
            header_dirs = { "modules/skottie/include" },
            lib_names = { "skottie" },
        })
    end,
}
