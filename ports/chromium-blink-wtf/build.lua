-- chromium-blink-wtf -- fine-grained atomic Chromium component (//third_party/blink/renderer/platform/wtf:wtf).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-blink-wtf",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic WTF (Web Template Framework) AtomicString, Vector, HashMap",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-partition-alloc", "icu4c" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/platform/wtf:wtf",
            header_dirs = { "third_party/blink/renderer/platform/wtf" },
            lib_names = { "blink_wtf" },
        })
    end,
}
