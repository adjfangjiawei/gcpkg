-- chromium-ui-accessibility -- fine-grained atomic Chromium component (//ui/accessibility:accessibility).
return {
    name = "chromium/ui/accessibility",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/accessibility atomic AXTree/AXNode screen-reader bridge",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/ui/gfx/geometry" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/accessibility:accessibility",
            header_dirs = { "ui/accessibility" },
            lib_names = { "accessibility" },
        })
    end,
}
