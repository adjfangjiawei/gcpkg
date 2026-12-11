-- chromium-net-ssl -- fine-grained atomic Chromium component (//net:net).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-net-ssl",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic SSLConfig, client certs, and TLS session cache",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-cert", "boringssl-ssl" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/ssl" },
            lib_names = { "net_ssl" },
        })
    end,
}
