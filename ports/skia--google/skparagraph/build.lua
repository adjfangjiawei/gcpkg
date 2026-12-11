-- skia-skparagraph -- atomic skia component port (//modules/skparagraph:skparagraph).
return {
    name = "skia--google/skparagraph",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic rich multi-style paragraph layout engine",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "skia--google/skshaper", "skia--google/skunicode" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/skparagraph:skparagraph",
            header_dirs = { "modules/skparagraph/include" },
            lib_names = { "skparagraph" },
        })
    end,
}
