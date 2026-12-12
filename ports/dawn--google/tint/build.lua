-- dawn-tint -- atomic dawn component port (//src/tint:libtint).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/tint:libtint",
            header_dirs = { "include/tint" },
            lib_names = { "tint" },
        })
    end,
}
