-- angle-common -- atomic angle component port (//:angle_common).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "angle-common",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://angleproject.org",
    description = "ANGLE atomic common utilities and math primitives",
    source = { url = "https://codeload.github.com/google/angle/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//:angle_common",
            header_dirs = { "src/common" },
            lib_names = { "angle_common" },
        })
    end,
}
