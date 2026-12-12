-- Pure build procedure for chromium/blink/network (//third_party/blink/renderer/platform/loader:loader; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/platform/loader:loader",
            header_dirs = { "third_party/blink/renderer/platform/loader" },
            lib_names = { "blink_loader" },
        })
    end,
}
