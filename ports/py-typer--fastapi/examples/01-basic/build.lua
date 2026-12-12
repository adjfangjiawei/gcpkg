-- Python example runner for py-typer--fastapi.
-- Also supports: gcpkg build --cmd "sh run.sh"
return {
    name = "py-typer-01-basic",
    dependencies = { "py-typer--fastapi" },
    build = function(ctx)
        ctx.exec({ "python3", "src/main.py" }, {
            cwd = ctx.project_dir,
            env = ctx.env,
            log = ctx.log,
        })
        gcpkg.log.step("py-typer Python example verified")
        return {}
    end,
}
