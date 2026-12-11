-- chromium-cc-scheduler -- fine-grained atomic Chromium component (//cc/scheduler:scheduler).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-cc-scheduler",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium cc atomic BeginFrame / VSync frame scheduling state machine",
    dependencies = { "chromium-src", "depot-tools", "chromium-cc-base" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/scheduler:scheduler",
            header_dirs = { "cc/scheduler" },
            lib_names = { "cc_scheduler" },
        })
    end,
}
