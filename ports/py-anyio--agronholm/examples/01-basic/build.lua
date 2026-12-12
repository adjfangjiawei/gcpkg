-- Python example runner for py-anyio--agronholm.
-- Also supports: gcpkg build --cmd "sh run.sh"
return {
    name = "py-anyio-01-basic",
    dependencies = { "py-anyio--agronholm" },
    build = function(ctx)
        ctx.exec({ "python3", "src/main.py" }, {
            cwd = ctx.project_dir,
            env = ctx.env,
            log = ctx.log,
        })
        gcpkg.log.step("py-anyio Python example verified")
        return {}
    end,
}
