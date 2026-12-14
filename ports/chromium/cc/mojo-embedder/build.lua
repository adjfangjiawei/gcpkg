-- Pure build procedure for chromium/cc/mojo-embedder (//cc/mojo_embedder:mojo_embedder; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/mojo_embedder:mojo_embedder",
            header_dirs = { "cc/mojo_embedder" },
            lib_names = { "cc_mojo_embedder" },
        })
    end,
}
