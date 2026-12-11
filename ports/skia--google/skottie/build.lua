-- skia-skottie -- atomic skia component port (//modules/skottie:skottie).
return {
    name = "skia--google/skottie",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic Lottie JSON vector animation player",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "skia--google/core", "skia--google/skshaper" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/skottie:skottie",
            header_dirs = { "modules/skottie/include" },
            lib_names = { "skottie" },
        })
    end,
}
