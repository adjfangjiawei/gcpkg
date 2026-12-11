-- chromium-net-disk-cache -- fine-grained atomic Chromium component (//net:net).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-net-disk-cache",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic SimpleCache & BlockFile HTTP disk cache",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-base" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/disk_cache" },
            lib_names = { "net_disk_cache" },
        })
    end,
}
