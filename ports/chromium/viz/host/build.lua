-- chromium-viz-host -- fine-grained atomic Chromium component (//components/viz/host:host).
return {
    name = "chromium/viz/host",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium viz atomic HostFrameSinkManager browser-side coordinator",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/viz/common", "chromium/mojo/bindings" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/viz/host:host",
            header_dirs = { "components/viz/host" },
            lib_names = { "viz_host" },
        })
    end,
}
