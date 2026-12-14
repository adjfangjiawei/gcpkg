-- Pure build procedure for chromium/components/filename-generation (//components/filename_generation:filename_generation; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/filename_generation:filename_generation",
            header_dirs = { "components/filename_generation" },
            lib_names = { "filename_generation" },
        })
    end,
}
