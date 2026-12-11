-- chromium-base-threading -- fine-grained atomic Chromium component (//base:base).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-base-threading",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic PlatformThread, Thread, SequenceChecker",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-synchronization" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/threading" },
            lib_names = { "base_threading" },
        })
    end,
}
