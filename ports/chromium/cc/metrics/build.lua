-- chromium-cc-metrics -- fine-grained atomic Chromium component (//cc/metrics:metrics).
return {
    name = "chromium/cc/metrics",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium cc atomic frame smoothness, jank, and latency metrics",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/cc/base", "chromium/base/metrics" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/metrics:metrics",
            header_dirs = { "cc/metrics" },
            lib_names = { "cc_metrics" },
        })
    end,
}
