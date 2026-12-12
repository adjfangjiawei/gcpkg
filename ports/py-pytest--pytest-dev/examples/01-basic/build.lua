-- Python example runner for py-pytest--pytest-dev.
-- Also supports: gcpkg build --cmd "sh run.sh"
return {
    name = "py-pytest-01-basic",
    dependencies = { "py-pytest--pytest-dev" },
    build = function(ctx)
        ctx.exec({ "python3", "src/main.py" }, {
            cwd = ctx.project_dir,
            env = ctx.env,
            log = ctx.log,
        })
        gcpkg.log.step("py-pytest Python example verified")
        return {}
    end,
}
