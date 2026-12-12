-- skia-ganesh -- atomic skia component port (//:skia).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:skia",
            header_dirs = { "include/gpu/ganesh" },
            lib_names = { "skia_ganesh" },
        })
    end,
}
