-- Pure build procedure for chromium/blink/webgl (//third_party/blink/renderer/modules/webgl:webgl; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/modules/webgl:webgl",
            header_dirs = { "third_party/blink/renderer/modules/webgl" },
            lib_names = { "blink_webgl" },
        })
    end,
}
