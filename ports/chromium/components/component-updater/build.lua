-- chromium-components-component-updater -- fine-grained atomic Chromium component (//components/component_updater:component_updater).
return {
    name = "chromium/components/component-updater",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/component_updater: CRX dynamic background component updater",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/url-request" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/component_updater:component_updater",
            header_dirs = { "components/component_updater" },
            lib_names = { "component_updater" },
        })
    end,
}
