local util = require("gcpkg.util")
return {
    name = "biome-lint-demo",
    version = "0.1.0",
    dependencies = { "biome" },
    build = function(ctx)
        local b = assert(ctx.dep("biome"), "missing biome")
        local bin = util.join(b.prefix, "bin", "biome")
        ctx.exec({ bin, "check", util.join(ctx.project_dir, "src", "clean.js") },
                 { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("biome check (lint + format) verified")
        return {}
    end,
}
