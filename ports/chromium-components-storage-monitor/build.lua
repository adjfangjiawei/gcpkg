-- chromium-components-storage-monitor -- fine-grained atomic Chromium component (//components/storage_monitor:storage_monitor).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-storage-monitor",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/storage_monitor: Removable USB/MTP media volume monitor",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-files" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/storage_monitor:storage_monitor",
            header_dirs = { "components/storage_monitor" },
            lib_names = { "storage_monitor" },
        })
    end,
}
