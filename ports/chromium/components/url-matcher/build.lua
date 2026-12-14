-- Pure build procedure for chromium/components/url-matcher (//components/url_matcher:url_matcher; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/url_matcher:url_matcher",
            header_dirs = { "components/url_matcher" },
            lib_names = { "url_matcher" },
        })
    end,
}
