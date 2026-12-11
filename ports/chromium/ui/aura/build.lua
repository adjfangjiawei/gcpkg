-- chromium-ui-aura -- fine-grained atomic Chromium component (//ui/aura:aura).
return {
    name = "chromium/ui/aura",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/aura atomic cross-platform window tree manager",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/ui/compositor", "chromium/ui/ozone" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/aura:aura",
            header_dirs = { "ui/aura" },
            lib_names = { "aura" },
        })
    end,
}
