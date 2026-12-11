-- chromium-blink-svg -- fine-grained atomic Chromium component (//third_party/blink/renderer/core/svg:svg).
return {
    name = "chromium/blink/svg",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic SVG DOM, SMIL animation, and vector layout",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/blink/dom", "chromium/blink/paint" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/core/svg:svg",
            header_dirs = { "third_party/blink/renderer/core/svg" },
            lib_names = { "blink_svg" },
        })
    end,
}
