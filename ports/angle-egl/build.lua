-- angle-egl -- atomic angle component port (//:libEGL).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "angle-egl",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://angleproject.org",
    description = "ANGLE atomic EGL 1.5 windowing context API (libEGL)",
    source = { url = "https://codeload.github.com/google/angle/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja", "angle-glesv2" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//:libEGL",
            header_dirs = { "include/EGL" },
            lib_names = { "EGL" },
        })
    end,
}
