-- Pure build procedure for chromium/mojo/base (//mojo/public/cpp/base:base; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//mojo/public/cpp/base:base",
            header_dirs = { "mojo/public/cpp/base" },
            lib_names = { "mojo_base_lib" },
        })
    end,
}
