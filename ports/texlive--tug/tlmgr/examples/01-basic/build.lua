return {
    name = "texlive--tug-tlmgr-example",
    dependencies = { "texlive--tug/tlmgr" },
    build = function(ctx)
        ctx.exec({ "sh", "run.sh" }, { cwd = ctx.src, env = ctx.env, log = ctx.log })
    end,
}
