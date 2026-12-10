local util = require("gcpkg.util")
return {
    name = "bun-bundle-js",
    version = "0.1.0",
    dependencies = { "bun" },
    build = function(ctx)
        local b = assert(ctx.dep("bun"), "missing bun")
        local bin = util.join(b.prefix, "bin", "bun")
        local outdir = util.join(ctx.build_dir, "dist")
        ctx.exec({ bin, "build", util.join(ctx.project_dir, "src", "entry.ts"), "--outdir", outdir },
                 { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("bun build bundle verified")
        return {}
    end,
}
