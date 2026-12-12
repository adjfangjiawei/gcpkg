return {
    name = "texlive--tug-example",
    dependencies = { "texlive--tug" },
    build = function(ctx)
        ctx.exec({ "sh", "run.sh" }, { cwd = ctx.src, env = ctx.env, log = ctx.log })
    end,
}
