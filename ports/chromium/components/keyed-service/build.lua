-- Pure build procedure for chromium/components/keyed-service (//components/keyed_service:keyed_service; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/keyed_service:keyed_service",
            header_dirs = { "components/keyed_service" },
            lib_names = { "keyed_service" },
        })
    end,
}
