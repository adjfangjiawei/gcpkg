-- chromium-gfx-font -- fine-grained atomic Chromium component (//ui/gfx:gfx).
return {
    name = "chromium/ui/gfx/font",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/gfx atomic RenderText, FontList, and HarfBuzz shaping",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/ui/gfx/geometry", "harfbuzz", "freetype" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gfx:gfx",
            header_dirs = { "ui/gfx" },
            lib_names = { "gfx_font" },
        })
    end,
}
