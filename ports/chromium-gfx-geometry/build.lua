-- chromium-gfx-geometry -- fine-grained atomic Chromium component (//ui/gfx/geometry:geometry).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-gfx-geometry",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/gfx atomic Point, Size, Rect, Transform, Vector3dF, Quaternion",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-numerics" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gfx/geometry:geometry",
            header_dirs = { "ui/gfx/geometry" },
            lib_names = { "geometry" },
        })
    end,
}
