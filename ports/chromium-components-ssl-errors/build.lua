-- chromium-components-ssl-errors -- fine-grained atomic Chromium component (//components/ssl_errors:ssl_errors).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-ssl-errors",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/ssl_errors: TLS certificate error classification & interstitials",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-cert" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/ssl_errors:ssl_errors",
            header_dirs = { "components/ssl_errors" },
            lib_names = { "ssl_errors" },
        })
    end,
}
