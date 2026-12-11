-- quiche-http2 -- atomic quiche component port (//quiche:http2).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "quiche-http2",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://github.com/google/quiche",
    description = "Chromium QUICHE atomic HTTP/2 HPACK & frame codec library",
    source = { url = "https://codeload.github.com/google/quiche/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "cmake[binary]", "ninja", "quiche-common" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//quiche:http2",
            header_dirs = { "quiche/http2" },
            lib_names = { "quiche_http2" },
        })
    end,
}
