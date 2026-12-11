-- chromium-storage-common -- fine-grained atomic Chromium component (//storage/common:common).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-storage-common",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic storage quota & file-system common types",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-files", "chromium-url" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//storage/common:common",
            header_dirs = { "storage/common" },
            lib_names = { "storage_common" },
        })
    end,
}
