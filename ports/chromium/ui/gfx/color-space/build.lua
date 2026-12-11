-- chromium-gfx-color-space -- fine-grained atomic Chromium component (//ui/gfx:color_space).
return {
    name = "chromium/ui/gfx/color-space",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/gfx atomic ICC/HDR/PQ/HLG ColorSpace & ColorTransform",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/ui/gfx/geometry", "skcms--google" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gfx:color_space",
            header_dirs = { "ui/gfx" },
            lib_names = { "color_space" },
        })
    end,
}
