-- chromium-services-preferences -- fine-grained atomic Chromium component (//services/preferences:preferences).
return {
    name = "chromium/services/preferences",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/preferences: Cross-process PrefService Mojo broker",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/components/prefs", "chromium/mojo/bindings" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/preferences:preferences",
            header_dirs = { "services/preferences" },
            lib_names = { "service_preferences" },
        })
    end,
}
