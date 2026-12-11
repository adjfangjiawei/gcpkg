-- skia-pathops -- atomic skia component port (//:skia).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "skia-pathops",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic boolean path geometry operations (union, intersect, difference)",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja", "skia-core" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//:skia",
            header_dirs = { "include/pathops" },
            lib_names = { "skia_pathops" },
        })
    end,
}
