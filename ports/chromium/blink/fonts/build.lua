-- Pure build procedure for chromium/blink/fonts (//third_party/blink/renderer/platform:platform; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/platform:platform",
            header_dirs = { "third_party/blink/renderer/platform/fonts" },
            lib_names = { "blink_fonts" },
        })
    end,
}
