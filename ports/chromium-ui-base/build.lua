-- chromium-ui-base -- fine-grained atomic Chromium component (//ui/base:base).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-ui-base",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/base atomic clipboard, drag-drop, l10n, IME, resource bundles",
    dependencies = { "chromium-src", "depot-tools", "chromium-ui-events", "chromium-gfx-font" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/base:base",
            header_dirs = { "ui/base" },
            lib_names = { "ui_base" },
        })
    end,
}
