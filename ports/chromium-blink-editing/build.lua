-- chromium-blink-editing -- fine-grained atomic Chromium component (//third_party/blink/renderer/core/editing:editing).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-blink-editing",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic selection, contenteditable, undo/redo, and IME",
    dependencies = { "chromium-src", "depot-tools", "chromium-blink-dom" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/core/editing:editing",
            header_dirs = { "third_party/blink/renderer/core/editing" },
            lib_names = { "blink_editing" },
        })
    end,
}
