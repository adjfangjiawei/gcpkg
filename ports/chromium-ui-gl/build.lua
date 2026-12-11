-- chromium-ui-gl -- fine-grained atomic Chromium component (//ui/gl:gl).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-ui-gl",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/gl atomic EGL/GLX/ANGLE OpenGL context wrapper",
    dependencies = { "chromium-src", "depot-tools", "chromium-gfx-geometry", "angle-egl" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gl:gl",
            header_dirs = { "ui/gl" },
            lib_names = { "gl_wrapper" },
        })
    end,
}
