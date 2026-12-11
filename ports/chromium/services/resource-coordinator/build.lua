-- chromium-services-resource-coordinator -- fine-grained atomic Chromium component (//services/resource_coordinator:resource_coordinator).
return {
    name = "chromium/services/resource-coordinator",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/resource_coordinator: Tab memory pressure & CPU throttling service",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/process", "chromium/mojo/bindings" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/resource_coordinator:resource_coordinator",
            header_dirs = { "services/resource_coordinator" },
            lib_names = { "service_resource_coordinator" },
        })
    end,
}
