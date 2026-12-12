-- Pure build procedure for chromium/sandbox/linux (//sandbox/linux:sandbox; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//sandbox/linux:sandbox",
            header_dirs = { "sandbox/linux" },
            lib_names = { "sandbox_linux" },
        })
    end,
}
