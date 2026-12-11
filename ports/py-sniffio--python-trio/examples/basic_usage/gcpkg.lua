return {
    name = "py-sniffio-basic_usage",
    version = "0.1.0",
    dependencies = { "py-sniffio" },
    build = function(ctx)
        ctx.exec({ "python3", "main.py" }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("ran py-sniffio-basic_usage")
        return {}
    end,
}
