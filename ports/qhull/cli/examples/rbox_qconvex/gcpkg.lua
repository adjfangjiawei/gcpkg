return {
    name = "qhull-cli-rbox_qconvex",
    version = "0.1.0",
    dependencies = { "qhull-cli" },
    build = function(ctx)
        ctx.exec({ "sh", "-c", 'rbox 10 D3 | qconvex s FA' }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("ran qhull-cli-rbox_qconvex")
        return {}
    end,
}
