-- chromium-blink-fetch -- fine-grained atomic Chromium component (//third_party/blink/renderer/core/fetch:fetch).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-blink-fetch",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic Fetch API, Request, Response, and ReadableStream",
    dependencies = { "chromium-src", "depot-tools", "chromium-blink-network", "chromium-blink-frame" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/core/fetch:fetch",
            header_dirs = { "third_party/blink/renderer/core/fetch" },
            lib_names = { "blink_fetch" },
        })
    end,
}
