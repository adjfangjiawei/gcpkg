-- chromium-viz-common -- fine-grained atomic Chromium component (//components/viz/common:common).
return {
    name = "chromium/viz/common",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium viz atomic FrameSinkId, CompositorFrame, RenderPass, BeginFrame",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/ui/gfx/geometry", "chromium/cc/base" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/viz/common:common",
            header_dirs = { "components/viz/common" },
            lib_names = { "viz_common" },
        })
    end,
}
