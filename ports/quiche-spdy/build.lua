-- quiche-spdy -- atomic quiche component port (//quiche:spdy).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "quiche-spdy",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://github.com/google/quiche",
    description = "Chromium QUICHE atomic SPDY/HTTP2 header & stream layer",
    source = { url = "https://codeload.github.com/google/quiche/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "cmake[binary]", "ninja", "quiche-common", "quiche-http2" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//quiche:spdy",
            header_dirs = { "quiche/spdy" },
            lib_names = { "quiche_spdy" },
        })
    end,
}
