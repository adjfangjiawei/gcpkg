-- chromium-net-disk-cache -- fine-grained atomic Chromium component (//net:net).
return {
    name = "chromium/net/disk-cache",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic SimpleCache & BlockFile HTTP disk cache",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/base" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/disk_cache" },
            lib_names = { "net_disk_cache" },
        })
    end,
}
