-- Python example runner for py-flask--pallets.
-- Also supports: gcpkg build --cmd "sh run.sh"
return {
    name = "py-flask-01-basic",
    dependencies = { "py-flask--pallets" },
    build = function(ctx)
        ctx.exec({ "python3", "src/main.py" }, {
            cwd = ctx.project_dir,
            env = ctx.env,
            log = ctx.log,
        })
        gcpkg.log.step("py-flask Python example verified")
        return {}
    end,
}
