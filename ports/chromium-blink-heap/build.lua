-- chromium-blink-heap -- fine-grained atomic Chromium component (//third_party/blink/renderer/platform/heap:heap).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-blink-heap",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic Oilpan garbage-collected DOM heap",
    dependencies = { "chromium-src", "depot-tools", "chromium-blink-wtf", "v8-cppgc" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/platform/heap:heap",
            header_dirs = { "third_party/blink/renderer/platform/heap" },
            lib_names = { "blink_heap" },
        })
    end,
}
