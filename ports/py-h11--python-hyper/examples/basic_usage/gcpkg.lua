return {
    name = "py-h11-basic_usage",
    version = "0.1.0",
    dependencies = { "py-h11" },
    build = function(ctx)
        ctx.exec({ "python3", "main.py" }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("ran py-h11-basic_usage")
        return {}
    end,
}
