-- chromium-blink-editing -- fine-grained atomic Chromium component (//third_party/blink/renderer/core/editing:editing).
return {
    name = "chromium/blink/editing",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic selection, contenteditable, undo/redo, and IME",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/blink/dom" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/core/editing:editing",
            header_dirs = { "third_party/blink/renderer/core/editing" },
            lib_names = { "blink_editing" },
        })
    end,
}
