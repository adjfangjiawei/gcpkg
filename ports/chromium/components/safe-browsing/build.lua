-- Pure build procedure for chromium/components/safe-browsing (//components/safe_browsing:safe_browsing; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/safe_browsing:safe_browsing",
            header_dirs = { "components/safe_browsing" },
            lib_names = { "safe_browsing" },
        })
    end,
}
