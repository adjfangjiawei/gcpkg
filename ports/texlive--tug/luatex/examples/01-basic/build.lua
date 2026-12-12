return {
    name = "texlive--tug-luatex-example",
    dependencies = { "texlive--tug/luatex" },
    build = function(ctx)
        ctx.exec({ "sh", "run.sh" }, { cwd = ctx.src, env = ctx.env, log = ctx.log })
    end,
}
