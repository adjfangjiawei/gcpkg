-- chromium-blink-dom -- fine-grained atomic Chromium component (//third_party/blink/renderer/core/dom:dom).
return {
    name = "chromium/blink/dom",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic DOM Document, Node, Element, ShadowRoot, MutationObserver",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/blink/heap" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/core/dom:dom",
            header_dirs = { "third_party/blink/renderer/core/dom" },
            lib_names = { "blink_dom" },
        })
    end,
}
