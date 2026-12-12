-- Pure build procedure for chromium/components/webdata (//components/webdata:webdata; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/webdata:webdata",
            header_dirs = { "components/webdata" },
            lib_names = { "webdata" },
        })
    end,
}
