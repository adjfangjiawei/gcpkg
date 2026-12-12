-- Pure build procedure for chromium/ui/gfx/font (//ui/gfx:gfx; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gfx:gfx",
            header_dirs = { "ui/gfx" },
            lib_names = { "gfx_font" },
        })
    end,
}
