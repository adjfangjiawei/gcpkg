-- Pure build procedure for chromium/services/on-device-model (//services/on_device_model:on_device_model; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/on_device_model:on_device_model",
            header_dirs = { "services/on_device_model" },
            lib_names = { "service_on_device_model" },
        })
    end,
}
