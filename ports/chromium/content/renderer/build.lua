-- chromium-content-renderer -- fine-grained atomic Chromium component (//content/renderer:renderer).
return {
    name = "chromium/content/renderer",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium content atomic sandboxed Renderer process (Blink + V8 + CC)",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/content/child", "chromium/blink/frame", "chromium/cc/mojo-embedder" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//content/renderer:renderer",
            header_dirs = { "content/renderer" },
            lib_names = { "content_renderer" },
        })
    end,
}
