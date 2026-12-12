-- quiche-quic -- atomic quiche component port (//quiche:quic).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//quiche:quic",
            header_dirs = { "quiche/quic" },
            lib_names = { "quiche_quic" },
        })
    end,
}
