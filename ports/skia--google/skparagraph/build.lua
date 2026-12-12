-- skia-skparagraph -- atomic skia component port (//modules/skparagraph:skparagraph).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//modules/skparagraph:skparagraph",
            header_dirs = { "modules/skparagraph/include" },
            lib_names = { "skparagraph" },
        })
    end,
}
