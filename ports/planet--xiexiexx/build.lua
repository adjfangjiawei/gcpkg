-- planet--xiexiexx 0.0.2024-4b41f28 -- header-only gcpkg port definition.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    name = "planet--xiexiexx",
    version = "0.0.2024-4b41f28",
    license = "MIT",
    homepage = "https://github.com/xiexiexx/Planet",
    description = "C++ algorithms and data structures reference library (Planet)",
    abi_surface = "header-only",

    source = {
        url = "https://codeload.github.com/xiexiexx/Planet/tar.gz/4b41f287e229",
        strip = 1,
    },
    dependencies = {},
    build = function(ctx)
        local srcInc = ctx.src
        local dstInc = util.join(ctx.prefix, "include", "planet")
        fs.mkdirs(dstInc)
        ctx.exec({ "cp", "-a", srcInc .. "/.", dstInc }, { log = ctx.log })
        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = {},
            libs = {},
            binaries = {},
        }
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
