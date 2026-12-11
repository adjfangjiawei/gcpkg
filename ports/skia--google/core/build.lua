-- skia-core -- atomic skia component port (//:skia).
return {
    name = "skia--google/core",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic 2D graphics core (SkCanvas, SkPath, SkPaint, SkImage, SkBitmap)",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "skcms--google", "zlib--madler" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:skia",
            header_dirs = { "include/core" },
            lib_names = { "skia" },
        })
    end,
}
