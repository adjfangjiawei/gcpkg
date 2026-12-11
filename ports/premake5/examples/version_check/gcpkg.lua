return {
    name = "premake5-version_check",
    version = "0.1.0",
    dependencies = { "premake5" },
    build = function(ctx)
        ctx.exec({ "sh", "-c", 'premake5 --version' }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("ran premake5-version_check")
        return {}
    end,
}
