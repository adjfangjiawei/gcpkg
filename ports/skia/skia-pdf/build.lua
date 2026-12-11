-- skia-pdf -- atomic skia component port (//:skia).
return {
    name = "skia-pdf",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic PDF document generation backend",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium-build-rules", "gn", "ninja", "skia-core", "zlib" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium-build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:skia",
            header_dirs = { "include/docs" },
            lib_names = { "skia_pdf" },
        })
    end,
}
