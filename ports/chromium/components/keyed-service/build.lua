-- chromium-components-keyed-service -- fine-grained atomic Chromium component (//components/keyed_service:keyed_service).
return {
    name = "chromium/components/keyed-service",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/keyed_service: Profile-scoped KeyedService dependency factory",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/memory" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/keyed_service:keyed_service",
            header_dirs = { "components/keyed_service" },
            lib_names = { "keyed_service" },
        })
    end,
}
