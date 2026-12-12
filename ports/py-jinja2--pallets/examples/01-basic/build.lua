-- Python example runner for py-jinja2--pallets.
-- Also supports: gcpkg build --cmd "sh run.sh"
return {
    name = "py-jinja2-01-basic",
    dependencies = { "py-jinja2--pallets" },
    build = function(ctx)
        ctx.exec({ "python3", "src/main.py" }, {
            cwd = ctx.project_dir,
            env = ctx.env,
            log = ctx.log,
        })
        gcpkg.log.step("py-jinja2 Python example verified")
        return {}
    end,
}
