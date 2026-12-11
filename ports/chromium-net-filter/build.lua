-- chromium-net-filter -- fine-grained atomic Chromium component (//net:net).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-net-filter",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic gzip/brotli/zstd content decoding streams",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-base", "zlib", "brotli-dec", "zstd" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/filter" },
            lib_names = { "net_filter" },
        })
    end,
}
