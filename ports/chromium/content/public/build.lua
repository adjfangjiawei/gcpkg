-- Pure build procedure for chromium/content/public (//content/public/common:common; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//content/public/common:common",
            header_dirs = { "content/public" },
            lib_names = { "content_public" },
        })
    end,
}
