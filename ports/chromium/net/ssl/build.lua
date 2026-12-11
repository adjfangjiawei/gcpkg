-- chromium-net-ssl -- fine-grained atomic Chromium component (//net:net).
return {
    name = "chromium/net/ssl",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic SSLConfig, client certs, and TLS session cache",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/cert", "boringssl--google/ssl" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/ssl" },
            lib_names = { "net_ssl" },
        })
    end,
}
