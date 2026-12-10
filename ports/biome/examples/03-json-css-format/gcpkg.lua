local util = require("gcpkg.util")
return {
    name = "biome-json-css-demo",
    version = "0.1.0",
    dependencies = { "biome" },
    build = function(ctx)
        local b = assert(ctx.dep("biome"), "missing biome")
        local bin = util.join(b.prefix, "bin", "biome")
        ctx.exec({ bin, "format", util.join(ctx.project_dir, "src") },
                 { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("biome JSON+CSS format verified")
        return {}
    end,
}
