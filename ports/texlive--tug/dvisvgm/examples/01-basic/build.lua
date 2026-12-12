return {
    name = "texlive--tug-dvisvgm-example",
    dependencies = { "texlive--tug/dvisvgm" },
    build = function(ctx)
        ctx.exec({ "sh", "run.sh" }, { cwd = ctx.src, env = ctx.env, log = ctx.log })
    end,
}
