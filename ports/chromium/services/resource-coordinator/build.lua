-- Pure build procedure for chromium/services/resource-coordinator (//services/resource_coordinator:resource_coordinator; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/resource_coordinator:resource_coordinator",
            header_dirs = { "services/resource_coordinator" },
            lib_names = { "service_resource_coordinator" },
        })
    end,
}
