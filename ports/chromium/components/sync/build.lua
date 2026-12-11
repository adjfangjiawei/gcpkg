-- chromium-components-sync -- fine-grained atomic Chromium component (//components/sync:sync).
return {
    name = "chromium/components/sync",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/sync: End-to-end encrypted cross-device Sync engine",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/components/leveldb-proto", "chromium/crypto" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/sync:sync",
            header_dirs = { "components/sync" },
            lib_names = { "sync" },
        })
    end,
}
