-- Pure build procedure for chromium/services/network (//services/network:network; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/network:network",
            header_dirs = { "services/network" },
            lib_names = { "service_network" },
        })
    end,
}
