-- skia-effects -- atomic skia component port (//:skia).
return {
    name = "skia--google/effects",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic shaders, color filters, image filters, path effects",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "skia--google/core" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:skia",
            header_dirs = { "include/effects" },
            lib_names = { "skia_effects" },
        })
    end,
}
