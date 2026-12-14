-- Pure build procedure for chromium/components/network-session-configurator (//components/network_session_configurator:network_session_configurator; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/network_session_configurator:network_session_configurator",
            header_dirs = { "components/network_session_configurator" },
            lib_names = { "network_session_configurator" },
        })
    end,
}
