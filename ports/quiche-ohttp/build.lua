-- quiche-ohttp -- atomic quiche component port (//quiche:oblivious_http).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "quiche-ohttp",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://github.com/google/quiche",
    description = "Chromium QUICHE atomic RFC 9458 Oblivious HTTP (OHTTP) library",
    source = { url = "https://codeload.github.com/google/quiche/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "cmake[binary]", "ninja", "quiche-common", "boringssl-crypto" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//quiche:oblivious_http",
            header_dirs = { "quiche/oblivious_http" },
            lib_names = { "quiche_ohttp" },
        })
    end,
}
