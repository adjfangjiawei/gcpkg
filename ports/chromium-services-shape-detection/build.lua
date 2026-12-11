-- chromium-services-shape-detection -- fine-grained atomic Chromium component (//services/shape_detection:shape_detection).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-services-shape-detection",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/shape_detection: Barcode/Face/Text shape detection service",
    dependencies = { "chromium-src", "depot-tools", "chromium-gfx-geometry", "chromium-mojo-bindings" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/shape_detection:shape_detection",
            header_dirs = { "services/shape_detection" },
            lib_names = { "service_shape_detection" },
        })
    end,
}
