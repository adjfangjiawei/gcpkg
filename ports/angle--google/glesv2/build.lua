-- angle-glesv2 -- atomic angle component port (//:libGLESv2).
return {
    name = "angle--google/glesv2",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://angleproject.org",
    description = "ANGLE atomic OpenGL ES 2.0/3.x implementation (libGLESv2)",
    source = { url = "https://codeload.github.com/google/angle/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "angle--google/common", "angle--google/translator", "angle--google/vulkan" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:libGLESv2",
            header_dirs = { "include/GLES2" },
            lib_names = { "GLESv2" },
        })
    end,
}
