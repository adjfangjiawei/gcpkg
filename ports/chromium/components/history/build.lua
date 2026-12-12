-- Pure build procedure for chromium/components/history (//components/history:history; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/history:history",
            header_dirs = { "components/history" },
            lib_names = { "history" },
        })
    end,
}
