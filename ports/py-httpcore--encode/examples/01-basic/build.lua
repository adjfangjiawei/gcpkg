-- Python example runner for py-httpcore--encode.
-- Also supports: gcpkg build --cmd "sh run.sh"
return {
    name = "py-httpcore-01-basic",
    dependencies = { "py-httpcore--encode" },
    build = function(ctx)
        ctx.exec({ "python3", "src/main.py" }, {
            cwd = ctx.project_dir,
            env = ctx.env,
            log = ctx.log,
        })
        gcpkg.log.step("py-httpcore Python example verified")
        return {}
    end,
}
