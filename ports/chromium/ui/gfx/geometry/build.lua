-- Pure build procedure for chromium/ui/gfx/geometry (//ui/gfx/geometry:geometry; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gfx/geometry:geometry",
            header_dirs = { "ui/gfx/geometry" },
            lib_names = { "geometry" },
        })
    end,
}
