-- chromium-ui-display -- fine-grained atomic Chromium component (//ui/display:display).
return {
    name = "chromium/ui/display",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/display atomic multi-monitor DPI/HDR display manager",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/ui/gfx/geometry" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/display:display",
            header_dirs = { "ui/display" },
            lib_names = { "display" },
        })
    end,
}
