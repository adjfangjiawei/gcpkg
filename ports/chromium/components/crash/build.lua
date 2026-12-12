-- Pure build procedure for chromium/components/crash (//components/crash:crash; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/crash:crash",
            header_dirs = { "components/crash" },
            lib_names = { "crash" },
        })
    end,
}
