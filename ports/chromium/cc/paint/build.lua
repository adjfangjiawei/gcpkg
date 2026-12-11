-- chromium-cc-paint -- fine-grained atomic Chromium component (//cc/paint:paint).
return {
    name = "chromium/cc/paint",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium cc atomic PaintOp display-list serialization & Skia playback",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/cc/base", "skia--google/core" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/paint:paint",
            header_dirs = { "cc/paint" },
            lib_names = { "cc_paint" },
        })
    end,
}
