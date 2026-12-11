-- chromium-services-proxy-resolver -- fine-grained atomic Chromium component (//services/proxy_resolver:proxy_resolver).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-services-proxy-resolver",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/proxy_resolver: Sandboxed V8 PAC script proxy-resolver service",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-proxy-resolution", "v8-core", "chromium-mojo-bindings" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/proxy_resolver:proxy_resolver",
            header_dirs = { "services/proxy_resolver" },
            lib_names = { "service_proxy_resolver" },
        })
    end,
}
