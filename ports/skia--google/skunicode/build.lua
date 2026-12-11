-- skia-skunicode -- atomic skia component port (//modules/skunicode:skunicode).
return {
    name = "skia--google/skunicode",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic Unicode BiDi/line-break/script segmentation library",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "skia--google/core", "icu4c--unicode-org" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/skunicode:skunicode",
            header_dirs = { "modules/skunicode/include" },
            lib_names = { "skunicode" },
        })
    end,
}
