-- skia-codec -- atomic skia component port (//:skia).
return {
    name = "skia--google/codec",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic image codec decoders (PNG, JPEG, WebP, GIF, BMP, ICO)",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "skia--google/core", "libpng--pnggroup", "libjpeg-turbo", "libwebp--webmproject" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:skia",
            header_dirs = { "include/codec" },
            lib_names = { "skia_codec" },
        })
    end,
}
