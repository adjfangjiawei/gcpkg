local util = require("gcpkg.util")
return {
    name = "cmark-cli-demo",
    version = "0.1.0",
    dependencies = { "cmark-cli" },
    build = function(ctx)
        local cli = assert(ctx.dep("cmark-cli"), "missing cmark-cli")
        local bin = util.join(cli.prefix, "bin", "cmark")
        ctx.exec({ "sh", "-c", "printf '# Hi *cmark*' | '" .. bin .. "'" },
                 { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("cmark-cli verified")
        return {}
    end,
}
