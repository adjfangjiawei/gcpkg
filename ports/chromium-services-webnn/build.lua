-- chromium-services-webnn -- fine-grained atomic Chromium component (//services/webnn:webnn).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-services-webnn",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/webnn: W3C WebNN hardware neural-network graph service",
    dependencies = { "chromium-src", "depot-tools", "chromium-mojo-bindings" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/webnn:webnn",
            header_dirs = { "services/webnn" },
            lib_names = { "service_webnn" },
        })
    end,
}
