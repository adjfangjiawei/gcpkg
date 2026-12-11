-- chromium-blink-css -- fine-grained atomic Chromium component (//third_party/blink/renderer/core/css:css).
return {
    name = "chromium/blink/css",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic CSS tokenizer, selector matcher, cascade, and ComputedStyle",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/blink/dom" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/core/css:css",
            header_dirs = { "third_party/blink/renderer/core/css" },
            lib_names = { "blink_css" },
        })
    end,
}
