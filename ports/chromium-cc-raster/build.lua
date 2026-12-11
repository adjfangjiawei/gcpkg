-- chromium-cc-raster -- fine-grained atomic Chromium component (//cc/raster:raster).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-cc-raster",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium cc atomic GPU/OneCopy/ZeroCopy/Bitmap tile rasterizers",
    dependencies = { "chromium-src", "depot-tools", "chromium-cc-tiles", "chromium-gpu-cmdbuf-client" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/raster:raster",
            header_dirs = { "cc/raster" },
            lib_names = { "cc_raster" },
        })
    end,
}
