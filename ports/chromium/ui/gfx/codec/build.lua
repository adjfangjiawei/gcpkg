-- chromium-gfx-codec -- fine-grained atomic Chromium component (//ui/gfx/codec:codec).
return {
    name = "chromium/ui/gfx/codec",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/gfx atomic PNG/JPEG/WebP SkBitmap codecs",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/ui/gfx/geometry", "skia--google/codec" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gfx/codec:codec",
            header_dirs = { "ui/gfx/codec" },
            lib_names = { "codec" },
        })
    end,
}
