-- Pure build procedure for chromium/components/discardable-memory (//components/discardable_memory:discardable_memory; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/discardable_memory:discardable_memory",
            header_dirs = { "components/discardable_memory" },
            lib_names = { "discardable_memory" },
        })
    end,
}
