-- hsperf 1.0 -- Read HotSpot JVM performance counters directly from shared memory.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    name = "hsperf--apangin",
    version = "1.0",
    license = "Apache-2.0",
    homepage = "https://github.com/apangin/hsperf",
    description = "Zero-overhead C utility and library to read HotSpot JVM hsperfdata counters",
    abi_surface = "c",
    source = {
        url = "https://codeload.github.com/apangin/hsperf/tar.gz/refs/tags/v1.0",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local bindir = util.join(ctx.prefix, "bin")
        local incdir = util.join(ctx.prefix, "include")
        fs.mkdirs(bindir); fs.mkdirs(incdir)
        ctx.exec({ "make", "CC=" .. (ctx.cc or "clang") }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        ctx.exec({ "cp", "-a", util.join(ctx.src, "hsperf"), util.join(bindir, "hsperf") }, { log = ctx.log })
        ctx.exec({ "bash", "-c", "cp -a *.h " .. incdir .. "/ 2>/dev/null || true" }, { cwd = ctx.src, log = ctx.log })
        return { includes = { incdir }, libdirs = {}, libs = {}, binaries = { bindir } }
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        binaries = { "@PREFIX@/bin" },
    },
}
