-- chromium-ui-compositor -- fine-grained atomic Chromium component (//ui/compositor:compositor).
return {
    name = "chromium/ui/compositor",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/compositor atomic Layer/Compositor UI animation tree",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/cc/trees", "chromium/viz/host" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/compositor:compositor",
            header_dirs = { "ui/compositor" },
            lib_names = { "compositor" },
        })
    end,
}
