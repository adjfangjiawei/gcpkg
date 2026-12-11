local util = require("gcpkg.util")
return {
    name = "dmidecode-cli",
    version = "0.1.0",
    dependencies = { "dmidecode" },
    build = function(ctx)
        local d = assert(ctx.dep("dmidecode"), "missing dmidecode")
        local bin = util.join(d.prefix, "sbin", "dmidecode")
        ctx.exec({ bin, "--version" }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("dmidecode --version verified")
        return {}
    end,
}
