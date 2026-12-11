-- quiche-balsa -- atomic quiche component port (//quiche:balsa).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "quiche-balsa",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://github.com/google/quiche",
    description = "Chromium QUICHE atomic Balsa HTTP/1.1 zero-copy parser",
    source = { url = "https://codeload.github.com/google/quiche/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "cmake[binary]", "ninja", "quiche-common" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//quiche:balsa",
            header_dirs = { "quiche/balsa" },
            lib_names = { "quiche_balsa" },
        })
    end,
}
