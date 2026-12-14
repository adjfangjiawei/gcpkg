-- Pure build procedure for chromium/mojo/core (//mojo/core/embedder:embedder; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//mojo/core/embedder:embedder",
            header_dirs = { "mojo/core" },
            lib_names = { "mojo_core_embedder" },
        })
    end,
}
