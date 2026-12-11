-- chromium-blink-paint -- fine-grained atomic Chromium component (//third_party/blink/renderer/core/paint:paint).
return {
    name = "chromium/blink/paint",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic paint property trees & display-list painter",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/blink/layout", "chromium/blink/graphics" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/core/paint:paint",
            header_dirs = { "third_party/blink/renderer/core/paint" },
            lib_names = { "blink_paint" },
        })
    end,
}
