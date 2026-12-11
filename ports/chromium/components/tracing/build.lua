-- chromium-components-tracing -- fine-grained atomic Chromium component (//components/tracing:tracing).
return {
    name = "chromium/components/tracing",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/tracing: Perfetto background tracing & startup config",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "perfetto-sdk--google" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/tracing:tracing",
            header_dirs = { "components/tracing" },
            lib_names = { "tracing" },
        })
    end,
}
