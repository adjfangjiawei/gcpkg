-- chromium-services-tracing -- fine-grained atomic Chromium component (//services/tracing:tracing).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-services-tracing",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/tracing: System-wide Perfetto multi-process tracing service",
    dependencies = { "chromium-src", "depot-tools", "perfetto-sdk", "chromium-mojo-bindings" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/tracing:tracing",
            header_dirs = { "services/tracing" },
            lib_names = { "service_tracing" },
        })
    end,
}
