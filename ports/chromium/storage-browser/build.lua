-- chromium-storage-browser -- fine-grained atomic Chromium component (//storage/browser:browser).
return {
    name = "chromium/storage-browser",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic Blob, Quota, CacheStorage, and FileSystem browser backend",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/storage-common", "chromium/sql", "leveldb--google" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//storage/browser:browser",
            header_dirs = { "storage/browser" },
            lib_names = { "storage_browser" },
        })
    end,
}
