-- Pure build procedure for chromium/components/update-client (//components/update_client:update_client; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/update_client:update_client",
            header_dirs = { "components/update_client" },
            lib_names = { "update_client" },
        })
    end,
}
