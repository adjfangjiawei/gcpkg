-- chromium-blink-graphics -- fine-grained atomic Chromium component (//third_party/blink/renderer/platform:platform).
return {
    name = "chromium/blink/graphics",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic GraphicsContext, CanvasResource, and GPU compositing",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/blink/heap", "chromium/cc/paint", "skia--google/core" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/platform:platform",
            header_dirs = { "third_party/blink/renderer/platform/graphics" },
            lib_names = { "blink_graphics" },
        })
    end,
}
