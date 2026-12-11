-- skia-svg -- atomic skia component port (//modules/svg:svg).
return {
    name = "skia--google/svg",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic SVG DOM parser and vector renderer",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "skia--google/core", "expat--libexpat" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/svg:svg",
            header_dirs = { "modules/svg/include" },
            lib_names = { "svg" },
        })
    end,
}
