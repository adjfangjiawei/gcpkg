return {
    name = "pocketpy-cli-run_script",
    version = "0.1.0",
    dependencies = { "pocketpy-cli" },
    build = function(ctx)
        ctx.exec({ "sh", "-c", 'pocketpy hello.py' }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("ran pocketpy-cli-run_script")
        return {}
    end,
}
