-- chromium-blink-indexeddb -- fine-grained atomic Chromium component (//third_party/blink/renderer/modules/indexeddb:indexeddb).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-blink-indexeddb",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic IndexedDB transactional browser database module",
    dependencies = { "chromium-src", "depot-tools", "chromium-blink-frame", "chromium-storage-browser" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/modules/indexeddb:indexeddb",
            header_dirs = { "third_party/blink/renderer/modules/indexeddb" },
            lib_names = { "blink_indexeddb" },
        })
    end,
}
