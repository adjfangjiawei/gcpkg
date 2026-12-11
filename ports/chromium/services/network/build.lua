-- chromium-services-network -- fine-grained atomic Chromium component (//services/network:network).
return {
    name = "chromium/services/network",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/network: Sandboxed Chromium Network Service (HTTP/3, DNS, Cookies, CORS)",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/url-request", "chromium/net/quic", "chromium/mojo/bindings" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/network:network",
            header_dirs = { "services/network" },
            lib_names = { "service_network" },
        })
    end,
}
