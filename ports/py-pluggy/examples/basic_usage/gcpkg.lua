return {
    name = "py-pluggy-basic_usage",
    version = "0.1.0",
    dependencies = { "py-pluggy" },
    build = function(ctx)
        ctx.exec({ "python3", "main.py" }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("ran py-pluggy-basic_usage")
        return {}
    end,
}
