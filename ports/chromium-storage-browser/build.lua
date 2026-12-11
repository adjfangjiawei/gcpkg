-- chromium-storage-browser -- fine-grained atomic Chromium component (//storage/browser:browser).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-storage-browser",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic Blob, Quota, CacheStorage, and FileSystem browser backend",
    dependencies = { "chromium-src", "depot-tools", "chromium-storage-common", "chromium-sql", "leveldb" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//storage/browser:browser",
            header_dirs = { "storage/browser" },
            lib_names = { "storage_browser" },
        })
    end,
}
