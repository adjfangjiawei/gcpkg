-- skia-core -- atomic skia component port (//:skia).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:skia",
            header_dirs = { "include/core" },
            lib_names = { "skia" },
        })
    end,
}
