return {
    name = "texlive--tug-xetex-example",
    dependencies = { "texlive--tug/xetex" },
    build = function(ctx)
        ctx.exec({ "sh", "run.sh" }, { cwd = ctx.src, env = ctx.env, log = ctx.log })
    end,
}
