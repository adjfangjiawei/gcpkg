-- chromium-ui-events -- fine-grained atomic Chromium component (//ui/events:events).
return {
    name = "chromium/ui/events",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/events atomic Key/Mouse/Touch/Scroll/Gesture event dispatch",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/ui/gfx/geometry" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/events:events",
            header_dirs = { "ui/events" },
            lib_names = { "events" },
        })
    end,
}
