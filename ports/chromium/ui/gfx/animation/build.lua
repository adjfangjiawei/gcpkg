-- chromium-gfx-animation -- fine-grained atomic Chromium component (//ui/gfx/animation:animation).
return {
    name = "chromium/ui/gfx/animation",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/gfx atomic Linear/Slide/Tween UI animations",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/ui/gfx/geometry", "chromium/base/time" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gfx/animation:animation",
            header_dirs = { "ui/gfx/animation" },
            lib_names = { "animation" },
        })
    end,
}
