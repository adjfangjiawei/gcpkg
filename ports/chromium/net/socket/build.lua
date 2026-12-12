-- Pure build procedure for chromium/net/socket (//net:net; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/socket" },
            lib_names = { "net_socket" },
        })
    end,
}
