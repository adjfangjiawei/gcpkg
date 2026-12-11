return {
    name = "py-markupsafe-basic_usage",
    version = "0.1.0",
    dependencies = { "py-markupsafe" },
    build = function(ctx)
        ctx.exec({ "python3", "main.py" }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("ran py-markupsafe-basic_usage")
        return {}
    end,
}
