-- Python example runner for py-starlette--encode.
-- Also supports: gcpkg build --cmd "sh run.sh"
return {
    name = "py-starlette-01-basic",
    dependencies = { "py-starlette--encode" },
    build = function(ctx)
        ctx.exec({ "python3", "src/main.py" }, {
            cwd = ctx.project_dir,
            env = ctx.env,
            log = ctx.log,
        })
        gcpkg.log.step("py-starlette Python example verified")
        return {}
    end,
}
