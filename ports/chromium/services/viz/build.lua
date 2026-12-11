-- chromium-services-viz -- fine-grained atomic Chromium component (//services/viz:viz).
return {
    name = "chromium/services/viz",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/viz: Viz GPU/Display compositor Mojo service",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/viz/service", "chromium/mojo/bindings" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/viz:viz",
            header_dirs = { "services/viz" },
            lib_names = { "service_viz" },
        })
    end,
}
