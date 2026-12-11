-- chromium-net-nqe -- fine-grained atomic Chromium component (//net:net).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-net-nqe",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic Network Quality Estimator (RTT/throughput)",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-base" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/nqe" },
            lib_names = { "net_nqe" },
        })
    end,
}
