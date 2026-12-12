return {
    name = "python-interpreter_check",
    version = "0.1.0",
    dependencies = { "toolchains/python" },
    build = function(ctx)
        ctx.exec({ "sh", "-c", 'python3 -c "import sys, json; print(\'python ok:\', sys.version.split()[0], json.dumps({\'ok\': True}))"' }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("ran python-interpreter_check")
        return {}
    end,
}
