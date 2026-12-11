-- chromium-cc-tiles -- fine-grained atomic Chromium component (//cc/tiles:tiles).
return {
    name = "chromium/cc/tiles",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium cc atomic TileManager, PictureLayerTiling, and priority queue",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/cc/paint" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/tiles:tiles",
            header_dirs = { "cc/tiles" },
            lib_names = { "cc_tiles" },
        })
    end,
}
