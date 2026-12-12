-- Pure build procedure for chromium/content/child (//content/child:child; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//content/child:child",
            header_dirs = { "content/child" },
            lib_names = { "content_child" },
        })
    end,
}
