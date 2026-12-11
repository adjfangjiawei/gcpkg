-- quiche-common -- atomic quiche component port (//quiche:quiche_common).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "quiche-common",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://github.com/google/quiche",
    description = "Chromium QUICHE atomic common buffers, platform, and wire framing",
    source = { url = "https://codeload.github.com/google/quiche/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "cmake[binary]", "ninja", "abseil", "boringssl-crypto" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//quiche:quiche_common",
            header_dirs = { "quiche/common" },
            lib_names = { "quiche_common" },
        })
    end,
}
