-- chromium-cc-layers -- fine-grained atomic Chromium component (//cc/layers:layers).
return {
    name = "chromium/cc/layers",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium cc atomic Layer, PictureLayer, SurfaceLayer, VideoLayer",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/cc/paint" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/layers:layers",
            header_dirs = { "cc/layers" },
            lib_names = { "cc_layers" },
        })
    end,
}
