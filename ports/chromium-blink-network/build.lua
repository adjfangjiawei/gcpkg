-- chromium-blink-network -- fine-grained atomic Chromium component (//third_party/blink/renderer/platform/loader:loader).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-blink-network",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic ResourceFetcher, CORS, CSP, and preload scanner",
    dependencies = { "chromium-src", "depot-tools", "chromium-blink-heap", "chromium-net-http" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/platform/loader:loader",
            header_dirs = { "third_party/blink/renderer/platform/loader" },
            lib_names = { "blink_loader" },
        })
    end,
}
