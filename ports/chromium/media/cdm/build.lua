-- Pure build procedure for chromium/media/cdm (//media/cdm:cdm; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/cdm:cdm",
            header_dirs = { "media/cdm" },
            lib_names = { "media_cdm" },
        })
    end,
}
