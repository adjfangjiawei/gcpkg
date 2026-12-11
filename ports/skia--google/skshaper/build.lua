-- skia-skshaper -- atomic skia component port (//modules/skshaper:skshaper).
return {
    name = "skia--google/skshaper",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic HarfBuzz/CoreText text shaping module",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "skia--google/core", "skia--google/skunicode", "harfbuzz" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/skshaper:skshaper",
            header_dirs = { "modules/skshaper/include" },
            lib_names = { "skshaper" },
        })
    end,
}
