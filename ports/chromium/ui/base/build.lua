-- chromium-ui-base -- fine-grained atomic Chromium component (//ui/base:base).
return {
    name = "chromium/ui/base",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/base atomic clipboard, drag-drop, l10n, IME, resource bundles",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/ui/events", "chromium/ui/gfx/font" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/base:base",
            header_dirs = { "ui/base" },
            lib_names = { "ui_base" },
        })
    end,
}
