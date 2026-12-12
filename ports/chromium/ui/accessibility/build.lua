-- Pure build procedure for chromium/ui/accessibility (//ui/accessibility:accessibility; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/accessibility:accessibility",
            header_dirs = { "ui/accessibility" },
            lib_names = { "accessibility" },
        })
    end,
}
