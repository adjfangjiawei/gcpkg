-- chromium-services-network -- fine-grained atomic Chromium component (//services/network:network).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-services-network",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/network: Sandboxed Chromium Network Service (HTTP/3, DNS, Cookies, CORS)",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-url-request", "chromium-net-quic", "chromium-mojo-bindings" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/network:network",
            header_dirs = { "services/network" },
            lib_names = { "service_network" },
        })
    end,
}
