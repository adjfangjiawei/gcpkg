-- angle-glesv2 -- atomic angle component port (//:libGLESv2).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "angle-glesv2",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://angleproject.org",
    description = "ANGLE atomic OpenGL ES 2.0/3.x implementation (libGLESv2)",
    source = { url = "https://codeload.github.com/google/angle/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja", "angle-common", "angle-translator", "angle-vulkan" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//:libGLESv2",
            header_dirs = { "include/GLES2" },
            lib_names = { "GLESv2" },
        })
    end,
}
