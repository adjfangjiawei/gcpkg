-- chromium-components-network-time -- fine-grained atomic Chromium component (//components/network_time:network_time).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-network-time",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/network_time: Secure HTTPS network clock tracker",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-url-request" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/network_time:network_time",
            header_dirs = { "components/network_time" },
            lib_names = { "network_time" },
        })
    end,
}
