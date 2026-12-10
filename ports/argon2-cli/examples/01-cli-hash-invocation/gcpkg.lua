local util = require("gcpkg.util")
return {
    name = "argon2-cli-demo",
    version = "0.1.0",
    dependencies = { "argon2-cli" },
    build = function(ctx)
        local cli = assert(ctx.dep("argon2-cli"), "missing argon2-cli")
        local bin = util.join(cli.prefix, "bin", "argon2")
        ctx.exec({ "sh", "-c", "printf 'password' | '" .. bin .. "' somesalt12345678 -id -t 1 -m 12 -p 1 -e" },
                 { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("argon2-cli invocation verified: " .. bin)
        return {}
    end,
}
