-- chromium-components-permissions -- fine-grained atomic Chromium component (//components/permissions:permissions).
return {
    name = "chromium/components/permissions",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/permissions: Origin permission prompt & chooser framework",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/components/content-settings" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/permissions:permissions",
            header_dirs = { "components/permissions" },
            lib_names = { "permissions" },
        })
    end,
}
