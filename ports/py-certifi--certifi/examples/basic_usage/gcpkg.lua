return {
    name = "py-certifi-basic_usage",
    version = "0.1.0",
    dependencies = { "py-certifi" },
    build = function(ctx)
        ctx.exec({ "python3", "main.py" }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("ran py-certifi-basic_usage")
        return {}
    end,
}
