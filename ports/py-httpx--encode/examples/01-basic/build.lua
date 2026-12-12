-- Python example runner for py-httpx--encode.
-- Also supports: gcpkg build --cmd "sh run.sh"
return {
    name = "py-httpx-01-basic",
    dependencies = { "py-httpx--encode" },
    build = function(ctx)
        ctx.exec({ "python3", "src/main.py" }, {
            cwd = ctx.project_dir,
            env = ctx.env,
            log = ctx.log,
        })
        gcpkg.log.step("py-httpx Python example verified")
        return {}
    end,
}
