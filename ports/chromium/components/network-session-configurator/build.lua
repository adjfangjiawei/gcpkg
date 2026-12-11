-- chromium-components-network-session-configurator -- fine-grained atomic Chromium component (//components/network_session_configurator:network_session_configurator).
return {
    name = "chromium/components/network-session-configurator",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/network_session_configurator: QUIC/HTTP2/TLS network session switches",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/http" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/network_session_configurator:network_session_configurator",
            header_dirs = { "components/network_session_configurator" },
            lib_names = { "network_session_configurator" },
        })
    end,
}
