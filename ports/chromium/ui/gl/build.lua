-- Pure build procedure for chromium/ui/gl (//ui/gl:gl; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gl:gl",
            header_dirs = { "ui/gl" },
            lib_names = { "gl_wrapper" },
        })
    end,
}
