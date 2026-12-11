-- angle-egl -- atomic angle component port (//:libEGL).
return {
    name = "angle--google/egl",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://angleproject.org",
    description = "ANGLE atomic EGL 1.5 windowing context API (libEGL)",
    source = { url = "https://codeload.github.com/google/angle/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "angle--google/glesv2" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:libEGL",
            header_dirs = { "include/EGL" },
            lib_names = { "EGL" },
        })
    end,
}
