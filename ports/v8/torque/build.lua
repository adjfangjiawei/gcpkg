-- v8-torque -- atomic v8 component port (//:torque).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:torque",
            header_dirs = { "src/torque" },
            lib_names = { "torque" },
        })
    end,
}
