return {
    name = "quickjs-cli-qjs_eval",
    version = "0.1.0",
    dependencies = { "quickjs-cli" },
    build = function(ctx)
        ctx.exec({ "sh", "-c", 'qjs -e "console.log(\'quickjs-cli ok:\', 21 * 2)"' }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("ran quickjs-cli-qjs_eval")
        return {}
    end,
}
