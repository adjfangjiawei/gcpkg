-- chromium-cc-trees -- fine-grained atomic Chromium component (//cc:cc).
return {
    name = "chromium/cc/trees",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium cc atomic LayerTreeHost & LayerTreeHostImpl compositor core",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/cc/layers", "chromium/cc/raster", "chromium/cc/scheduler", "chromium/cc/animation" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc:cc",
            header_dirs = { "cc/trees" },
            lib_names = { "cc_trees" },
        })
    end,
}
