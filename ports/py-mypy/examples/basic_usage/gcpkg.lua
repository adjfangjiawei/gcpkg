return {
    name = "py-mypy-basic_usage",
    version = "0.1.0",
    dependencies = { "py-mypy" },
    build = function(ctx)
        ctx.exec({ "python3", "main.py" }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("ran py-mypy-basic_usage")
        return {}
    end,
}
