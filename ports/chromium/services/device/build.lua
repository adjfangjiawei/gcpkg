-- Pure build procedure for chromium/services/device (//services/device:device; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/device:device",
            header_dirs = { "services/device" },
            lib_names = { "service_device" },
        })
    end,
}
