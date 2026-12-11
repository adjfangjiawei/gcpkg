-- chromium-net-dns -- fine-grained atomic Chromium component (//net:net).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-net-dns",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic async DNS / DoH (DNS-over-HTTPS) resolver",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-base" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/dns" },
            lib_names = { "net_dns" },
        })
    end,
}
