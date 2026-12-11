-- chromium-net-quic -- fine-grained atomic Chromium component (//net:net).
return {
    name = "chromium/net/quic",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic QUIC / HTTP/3 client session & 0-RTT engine",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/http", "quiche--google/quic" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/quic" },
            lib_names = { "net_quic" },
        })
    end,
}
