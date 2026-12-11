-- chromium-cc-base -- fine-grained atomic Chromium component (//cc/base:base).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-cc-base",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium cc atomic math, region, tiling, and rolling-time utilities",
    dependencies = { "chromium-src", "depot-tools", "chromium-gfx-geometry" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/base:base",
            header_dirs = { "cc/base" },
            lib_names = { "cc_base" },
        })
    end,
}
