-- Python example runner for py-uvicorn--encode.
-- Also supports: gcpkg build --cmd "sh run.sh"
return {
    name = "py-uvicorn-01-basic",
    dependencies = { "py-uvicorn--encode" },
    build = function(ctx)
        ctx.exec({ "python3", "src/main.py" }, {
            cwd = ctx.project_dir,
            env = ctx.env,
            log = ctx.log,
        })
        gcpkg.log.step("py-uvicorn Python example verified")
        return {}
    end,
}
