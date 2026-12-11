-- quiche-quic -- atomic quiche component port (//quiche:quic).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "quiche-quic",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://github.com/google/quiche",
    description = "Chromium QUICHE atomic QUIC & HTTP/3 transport protocol library",
    source = { url = "https://codeload.github.com/google/quiche/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "cmake[binary]", "ninja", "quiche-common", "quiche-http2", "boringssl-ssl" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//quiche:quic",
            header_dirs = { "quiche/quic" },
            lib_names = { "quiche_quic" },
        })
    end,
}
