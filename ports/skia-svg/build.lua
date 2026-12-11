-- skia-svg -- atomic skia component port (//modules/svg:svg).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "skia-svg",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic SVG DOM parser and vector renderer",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja", "skia-core", "expat" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/svg:svg",
            header_dirs = { "modules/svg/include" },
            lib_names = { "svg" },
        })
    end,
}
