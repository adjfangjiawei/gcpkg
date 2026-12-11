return {
    name = "py-wheel-basic_usage",
    version = "0.1.0",
    dependencies = { "py-wheel" },
    build = function(ctx)
        ctx.exec({ "python3", "main.py" }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("ran py-wheel-basic_usage")
        return {}
    end,
}
