return {
    name = "py-tomli-basic_usage",
    version = "0.1.0",
    dependencies = { "py-tomli" },
    build = function(ctx)
        ctx.exec({ "python3", "main.py" }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("ran py-tomli-basic_usage")
        return {}
    end,
}
