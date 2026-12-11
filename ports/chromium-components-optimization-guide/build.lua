-- chromium-components-optimization-guide -- fine-grained atomic Chromium component (//components/optimization_guide:optimization_guide).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-optimization-guide",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/optimization_guide: On-device ML model & page optimization hints",
    dependencies = { "chromium-src", "depot-tools", "protobuf-lite", "chromium-base-task" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/optimization_guide:optimization_guide",
            header_dirs = { "components/optimization_guide" },
            lib_names = { "optimization_guide" },
        })
    end,
}
