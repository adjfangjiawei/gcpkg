-- Pure build procedure for chromium/storage/browser (//storage/browser:browser; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//storage/browser:browser",
            header_dirs = { "storage/browser" },
            lib_names = { "storage_browser" },
        })
    end,
}
