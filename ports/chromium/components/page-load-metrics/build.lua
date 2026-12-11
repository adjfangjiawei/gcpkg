-- chromium-components-page-load-metrics -- fine-grained atomic Chromium component (//components/page_load_metrics:page_load_metrics).
return {
    name = "chromium/components/page-load-metrics",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/page_load_metrics: Core Web Vitals (LCP/CLS/INP/FCP) observer",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/metrics" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/page_load_metrics:page_load_metrics",
            header_dirs = { "components/page_load_metrics" },
            lib_names = { "page_load_metrics" },
        })
    end,
}
