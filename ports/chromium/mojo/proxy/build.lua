-- Pure build procedure for chromium/mojo/proxy (//mojo/proxy:mojo_proxy; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//mojo/proxy:mojo_proxy",
            header_dirs = { "mojo/proxy" },
            lib_names = { "mojo_proxy" },
        })
    end,
}
