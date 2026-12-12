-- Pure build procedure for chromium/blink/heap (//third_party/blink/renderer/platform/heap:heap; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/platform/heap:heap",
            header_dirs = { "third_party/blink/renderer/platform/heap" },
            lib_names = { "blink_heap" },
        })
    end,
}
