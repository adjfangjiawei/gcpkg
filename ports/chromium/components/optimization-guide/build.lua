-- Pure build procedure for chromium/components/optimization-guide (//components/optimization_guide:optimization_guide; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/optimization_guide:optimization_guide",
            header_dirs = { "components/optimization_guide" },
            lib_names = { "optimization_guide" },
        })
    end,
}
