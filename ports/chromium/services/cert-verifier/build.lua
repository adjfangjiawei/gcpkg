-- chromium-services-cert-verifier -- fine-grained atomic Chromium component (//services/cert_verifier:cert_verifier).
return {
    name = "chromium/services/cert-verifier",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/cert_verifier: Out-of-process X.509 certificate verifier service",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/cert", "chromium/mojo/bindings" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/cert_verifier:cert_verifier",
            header_dirs = { "services/cert_verifier" },
            lib_names = { "service_cert_verifier" },
        })
    end,
}
