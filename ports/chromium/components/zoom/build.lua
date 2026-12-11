-- chromium-components-zoom -- fine-grained atomic Chromium component (//components/zoom:zoom).
return {
    name = "chromium/components/zoom",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/zoom: Per-host page zoom level controller",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/components/prefs" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/zoom:zoom",
            header_dirs = { "components/zoom" },
            lib_names = { "zoom" },
        })
    end,
}
