local util = require("gcpkg.util")
return {
    name = "deno-eval-ts",
    version = "0.1.0",
    dependencies = { "deno" },
    build = function(ctx)
        local d = assert(ctx.dep("deno"), "missing deno")
        local bin = util.join(d.prefix, "bin", "deno")
        ctx.exec({ bin, "run", util.join(ctx.project_dir, "src", "hello.ts") },
                 { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("deno run TypeScript verified")
        return {}
    end,
}
