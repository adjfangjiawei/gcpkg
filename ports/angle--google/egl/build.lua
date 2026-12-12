-- angle-egl -- atomic angle component port (//:libEGL).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:libEGL",
            header_dirs = { "include/EGL" },
            lib_names = { "EGL" },
        })
    end,
}
