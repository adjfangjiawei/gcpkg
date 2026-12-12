-- dawn-proc -- atomic dawn component port (//src/dawn:proc).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/dawn:proc",
            header_dirs = { "include/dawn" },
            lib_names = { "dawn_proc" },
        })
    end,
}
