-- Pure build procedure for chromium/components/download (//components/download:download; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/download:download",
            header_dirs = { "components/download" },
            lib_names = { "download" },
        })
    end,
}
