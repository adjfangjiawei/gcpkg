-- chromium-net-cert -- fine-grained atomic Chromium component (//net:net).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-net-cert",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic X.509 certificate verification, CT, OCSP, CRLSet",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-base", "boringssl-pki" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/cert" },
            lib_names = { "net_cert" },
        })
    end,
}
