-- quiche-spdy -- atomic quiche component port (//quiche:spdy).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//quiche:spdy",
            header_dirs = { "quiche/spdy" },
            lib_names = { "quiche_spdy" },
        })
    end,
}
