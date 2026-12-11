-- chromium-net-filter -- fine-grained atomic Chromium component (//net:net).
return {
    name = "chromium/net/filter",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic gzip/brotli/zstd content decoding streams",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/base", "zlib--madler", "brotli--google/dec", "zstd--facebook" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/filter" },
            lib_names = { "net_filter" },
        })
    end,
}
