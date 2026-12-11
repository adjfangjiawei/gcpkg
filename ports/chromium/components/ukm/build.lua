-- chromium-components-ukm -- fine-grained atomic Chromium component (//components/ukm:ukm).
return {
    name = "chromium/components/ukm",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/ukm: URL-Keyed Metrics structured telemetry collector",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/components/metrics" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/ukm:ukm",
            header_dirs = { "components/ukm" },
            lib_names = { "ukm" },
        })
    end,
}
