-- chromium-gfx-color-space -- fine-grained atomic Chromium component (//ui/gfx:color_space).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-gfx-color-space",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/gfx atomic ICC/HDR/PQ/HLG ColorSpace & ColorTransform",
    dependencies = { "chromium-src", "depot-tools", "chromium-gfx-geometry", "skcms" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gfx:color_space",
            header_dirs = { "ui/gfx" },
            lib_names = { "color_space" },
        })
    end,
}
