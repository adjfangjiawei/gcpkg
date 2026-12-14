-- Pure build procedure for chromium/components/gcm-driver (//components/gcm_driver:gcm_driver; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/gcm_driver:gcm_driver",
            header_dirs = { "components/gcm_driver" },
            lib_names = { "gcm_driver" },
        })
    end,
}
