-- chromium-base-debug -- fine-grained atomic Chromium component (//base:base).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-base-debug",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic StackTrace, CrashKey, Profiler",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-logging" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/debug" },
            lib_names = { "base_debug" },
        })
    end,
}
