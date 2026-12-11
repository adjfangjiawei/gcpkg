-- chromium-net-base -- fine-grained atomic Chromium component (//net:net).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-net-base",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic network addresses, IOBuffer, IsolationInfo, NetError",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-task", "chromium-url", "chromium-crypto" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/base" },
            lib_names = { "net_base" },
        })
    end,
}
