-- angle-common -- atomic angle component port (//:angle_common).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:angle_common",
            header_dirs = { "src/common" },
            lib_names = { "angle_common" },
        })
    end,
}
