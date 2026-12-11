-- chromium-gfx-range -- fine-grained atomic Chromium component (//ui/gfx/range:range).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-gfx-range",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/gfx atomic text selection Range",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-numerics" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gfx/range:range",
            header_dirs = { "ui/gfx/range" },
            lib_names = { "range" },
        })
    end,
}
