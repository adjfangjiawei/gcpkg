-- Pure build procedure for chromium/sandbox/policy (//sandbox/policy:policy; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//sandbox/policy:policy",
            header_dirs = { "sandbox/policy" },
            lib_names = { "sandbox_policy" },
        })
    end,
}
