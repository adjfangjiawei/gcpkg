return {
    name = "texlive--tug-pdftex-example",
    dependencies = { "texlive--tug/pdftex" },
    build = function(ctx)
        ctx.exec({ "sh", "run.sh" }, { cwd = ctx.src, env = ctx.env, log = ctx.log })
    end,
}
