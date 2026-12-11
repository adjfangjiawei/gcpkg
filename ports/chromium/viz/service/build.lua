-- chromium-viz-service -- fine-grained atomic Chromium component (//components/viz/service:service).
return {
    name = "chromium/viz/service",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium viz atomic Display, SurfaceAggregator, and SkiaOutputDevice",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/viz/common", "chromium/gpu/cmdbuf-service", "skia--google/ganesh" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/viz/service:service",
            header_dirs = { "components/viz/service" },
            lib_names = { "viz_service" },
        })
    end,
}
