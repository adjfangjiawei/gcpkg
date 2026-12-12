-- Python example runner for py-markdown-it-py--executablebooks.
-- Also supports: gcpkg build --cmd "sh run.sh"
return {
    name = "py-markdown-it-py-01-basic",
    dependencies = { "py-markdown-it-py--executablebooks" },
    build = function(ctx)
        ctx.exec({ "python3", "src/render_markdown.py" }, {
            cwd = ctx.project_dir,
            env = ctx.env,
            log = ctx.log,
        })
        gcpkg.log.step("py-markdown-it-py Python example verified")
        return {}
    end,
}
