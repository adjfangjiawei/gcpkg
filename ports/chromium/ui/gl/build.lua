-- chromium-ui-gl -- fine-grained atomic Chromium component (//ui/gl:gl).
return {
    name = "chromium/ui/gl",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/gl atomic EGL/GLX/ANGLE OpenGL context wrapper",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/ui/gfx/geometry", "angle--google/egl" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gl:gl",
            header_dirs = { "ui/gl" },
            lib_names = { "gl_wrapper" },
        })
    end,
}
