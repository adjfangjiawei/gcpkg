-- chromium-ui-ozone -- fine-grained atomic Chromium component (//ui/ozone:ozone).
return {
    name = "chromium/ui/ozone",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/ozone atomic Wayland/X11/DRM/Headless platform abstraction",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/ui/events", "chromium/ui/display", "chromium/ui/gl", "wayland-client--freedesktop" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/ozone:ozone",
            header_dirs = { "ui/ozone" },
            lib_names = { "ozone" },
        })
    end,
}
