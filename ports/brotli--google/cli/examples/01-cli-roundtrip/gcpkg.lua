local util = require("gcpkg.util")
return {
    name = "brotli-cli-roundtrip",
    version = "0.1.0",
    dependencies = { "brotli-cli" },
    build = function(ctx)
        local cli = assert(ctx.dep("brotli-cli"), "missing brotli-cli")
        local bin = util.join(cli.prefix, "bin", "brotli")
        ctx.exec({ "sh", "-c", "printf 'hello brotli cli!' | '" .. bin .. "' -c | '" .. bin .. "' -dc" },
                 { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("brotli-cli compress+decompress verified")
        return {}
    end,
}
