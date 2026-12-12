-- Pure build procedure for chromium/blink/layout (//third_party/blink/renderer/core/layout:layout; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/core/layout:layout",
            header_dirs = { "third_party/blink/renderer/core/layout" },
            lib_names = { "blink_layout" },
        })
    end,
}
