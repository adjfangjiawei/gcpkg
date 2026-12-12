-- Pure build procedure for chromium/services/preferences (//services/preferences:preferences; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/preferences:preferences",
            header_dirs = { "services/preferences" },
            lib_names = { "service_preferences" },
        })
    end,
}
