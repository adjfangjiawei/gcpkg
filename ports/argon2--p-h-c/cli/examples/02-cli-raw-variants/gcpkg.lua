local util = require("gcpkg.util")
return {
    name = "argon2-cli-variants",
    version = "0.1.0",
    dependencies = { "argon2-cli" },
    build = function(ctx)
        local cli = assert(ctx.dep("argon2-cli"), "missing argon2-cli")
        local bin = util.join(cli.prefix, "bin", "argon2")
        for _, mode in ipairs({ "-id", "-i", "-d" }) do
            ctx.exec({ "sh", "-c", "printf 'secret' | '" .. bin .. "' 0123456789abcdef " .. mode .. " -t 1 -m 10 -p 1 -r" },
                     { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        end
        gcpkg.log.step("argon2-cli all modes (-id/-i/-d) verified")
        return {}
    end,
}
