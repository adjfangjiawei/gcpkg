-- chromium-components-sync -- fine-grained atomic Chromium component (//components/sync:sync).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-sync",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/sync: End-to-end encrypted cross-device Sync engine",
    dependencies = { "chromium-src", "depot-tools", "chromium-components-leveldb-proto", "chromium-crypto" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/sync:sync",
            header_dirs = { "components/sync" },
            lib_names = { "sync" },
        })
    end,
}
