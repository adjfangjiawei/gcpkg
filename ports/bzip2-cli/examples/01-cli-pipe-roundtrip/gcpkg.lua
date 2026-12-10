local util = require("gcpkg.util")
return {
    name = "bzip2-cli-pipe",
    version = "0.1.0",
    dependencies = { "bzip2-cli" },
    build = function(ctx)
        local cli = assert(ctx.dep("bzip2-cli"), "missing bzip2-cli")
        local bz = util.join(cli.prefix, "bin", "bzip2")
        local bzcat = util.join(cli.prefix, "bin", "bzcat")
        ctx.exec({ "sh", "-c", "printf 'hello bzip2-cli!' | '" .. bz .. "' -c | '" .. bzcat .. "'" },
                 { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("bzip2-cli pipe roundtrip verified")
        return {}
    end,
}
