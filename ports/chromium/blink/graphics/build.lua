-- Pure build procedure for chromium/blink/graphics (//third_party/blink/renderer/platform:platform; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/platform:platform",
            header_dirs = { "third_party/blink/renderer/platform/graphics" },
            lib_names = { "blink_graphics" },
        })
    end,
}
