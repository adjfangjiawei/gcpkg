-- Pure build procedure for chromium/blink/wtf (//third_party/blink/renderer/platform/wtf:wtf; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/platform/wtf:wtf",
            header_dirs = { "third_party/blink/renderer/platform/wtf" },
            lib_names = { "blink_wtf" },
        })
    end,
}
