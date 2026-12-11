local util = require("gcpkg.util")
return {
    name = "brotli-cli-quality",
    version = "0.1.0",
    dependencies = { "brotli-cli" },
    build = function(ctx)
        local cli = assert(ctx.dep("brotli-cli"), "missing brotli-cli")
        local bin = util.join(cli.prefix, "bin", "brotli")
        ctx.exec({ bin, "--version" }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        ctx.exec({ "sh", "-c", "printf 'aaaaabbbbbccccc' | '" .. bin .. "' -q 6 -c | '" .. bin .. "' -dc" },
                 { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("brotli-cli quality levels verified")
        return {}
    end,
}
