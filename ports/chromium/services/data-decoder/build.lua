-- Pure build procedure for chromium/services/data-decoder (//services/data_decoder:data_decoder; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/data_decoder:data_decoder",
            header_dirs = { "services/data_decoder" },
            lib_names = { "service_data_decoder" },
        })
    end,
}
