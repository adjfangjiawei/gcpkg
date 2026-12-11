-- chromium-gfx-codec -- fine-grained atomic Chromium component (//ui/gfx/codec:codec).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-gfx-codec",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/gfx atomic PNG/JPEG/WebP SkBitmap codecs",
    dependencies = { "chromium-src", "depot-tools", "chromium-gfx-geometry", "skia-codec" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gfx/codec:codec",
            header_dirs = { "ui/gfx/codec" },
            lib_names = { "codec" },
        })
    end,
}
