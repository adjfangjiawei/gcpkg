-- Pure build procedure for chromium/components/security-state (//components/security_state:security_state; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/security_state:security_state",
            header_dirs = { "components/security_state" },
            lib_names = { "security_state" },
        })
    end,
}
