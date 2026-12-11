-- chromium-components-metrics -- fine-grained atomic Chromium component (//components/metrics:metrics).
return {
    name = "chromium/components/metrics",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/metrics: UMA telemetry protobuf log & upload service",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/metrics", "protobuf--protocolbuffers/lite" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/metrics:metrics",
            header_dirs = { "components/metrics" },
            lib_names = { "metrics" },
        })
    end,
}
