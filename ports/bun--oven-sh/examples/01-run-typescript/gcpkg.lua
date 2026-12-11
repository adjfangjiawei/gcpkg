local util = require("gcpkg.util")
return {
    name = "bun-run-ts",
    version = "0.1.0",
    dependencies = { "bun" },
    build = function(ctx)
        local b = assert(ctx.dep("bun"), "missing bun")
        local bin = util.join(b.prefix, "bin", "bun")
        ctx.exec({ bin, "run", util.join(ctx.project_dir, "src", "hello.ts") },
                 { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("bun run TypeScript verified")
        return {}
    end,
}
