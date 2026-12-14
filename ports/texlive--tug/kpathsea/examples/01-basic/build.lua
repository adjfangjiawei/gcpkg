return {
    name = "kpathsea-example",
    dependencies = { "texlive--tug/kpathsea" },
    build = function(ctx)
        local cc = ctx.use("plugins/systems/cc")
        cc.compile_and_link(ctx, {
            sources = { "src/main.c" },
            output = "kpathsea_example",
            lang = "c",
        })
    end,
}
