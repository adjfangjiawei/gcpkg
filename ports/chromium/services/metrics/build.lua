-- chromium-services-metrics -- fine-grained atomic Chromium component (//services/metrics:metrics).
return {
    name = "chromium/services/metrics",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/metrics: Cross-process UKM/UMA metrics Mojo service",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/components/metrics", "chromium/mojo/bindings" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/metrics:metrics",
            header_dirs = { "services/metrics" },
            lib_names = { "service_metrics" },
        })
    end,
}
