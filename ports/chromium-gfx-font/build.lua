-- chromium-gfx-font -- fine-grained atomic Chromium component (//ui/gfx:gfx).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-gfx-font",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/gfx atomic RenderText, FontList, and HarfBuzz shaping",
    dependencies = { "chromium-src", "depot-tools", "chromium-gfx-geometry", "harfbuzz", "freetype" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gfx:gfx",
            header_dirs = { "ui/gfx" },
            lib_names = { "gfx_font" },
        })
    end,
}
