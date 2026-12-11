-- skia-skunicode -- atomic skia component port (//modules/skunicode:skunicode).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "skia-skunicode",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic Unicode BiDi/line-break/script segmentation library",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja", "skia-core", "icu4c" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/skunicode:skunicode",
            header_dirs = { "modules/skunicode/include" },
            lib_names = { "skunicode" },
        })
    end,
}
