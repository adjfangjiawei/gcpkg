-- chromium-net-cert -- fine-grained atomic Chromium component (//net:net).
return {
    name = "chromium/net/cert",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic X.509 certificate verification, CT, OCSP, CRLSet",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/base", "boringssl--google/pki" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/cert" },
            lib_names = { "net_cert" },
        })
    end,
}
