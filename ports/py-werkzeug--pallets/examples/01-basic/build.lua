-- Python example runner for py-werkzeug--pallets.
-- Also supports: gcpkg build --cmd "sh run.sh"
return {
    name = "py-werkzeug-01-basic",
    dependencies = { "py-werkzeug--pallets" },
    build = function(ctx)
        ctx.exec({ "python3", "src/main.py" }, {
            cwd = ctx.project_dir,
            env = ctx.env,
            log = ctx.log,
        })
        gcpkg.log.step("py-werkzeug Python example verified")
        return {}
    end,
}
