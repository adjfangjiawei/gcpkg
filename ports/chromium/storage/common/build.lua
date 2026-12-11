-- chromium-storage-common -- fine-grained atomic Chromium component (//storage/common:common).
return {
    name = "chromium/storage/common",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic storage quota & file-system common types",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/files", "chromium/url" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//storage/common:common",
            header_dirs = { "storage/common" },
            lib_names = { "storage_common" },
        })
    end,
}
