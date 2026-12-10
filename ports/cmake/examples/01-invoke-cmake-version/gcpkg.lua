local util = require("gcpkg.util")
return {
    name = "cmake-tool-demo",
    version = "0.1.0",
    dependencies = { "cmake" },
    build = function(ctx)
        local cm = assert(ctx.dep("cmake"), "missing cmake")
        local bin = util.join(cm.prefix, "bin", "cmake")
        ctx.exec({ bin, "--version" }, { cwd = ctx.project_dir, log = ctx.log, env = ctx.env })
        gcpkg.log.step("cmake tool port verified: " .. bin)
        return {}
    end,
}
