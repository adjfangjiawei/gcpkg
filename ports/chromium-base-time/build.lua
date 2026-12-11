-- chromium-base-time -- fine-grained atomic Chromium component (//base:base).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-base-time",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic Time, TimeTicks, TimeDelta clocks",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-numerics" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/time" },
            lib_names = { "base_time" },
        })
    end,
}
