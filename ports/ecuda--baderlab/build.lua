-- ecuda--baderlab 2.0 -- header-only gcpkg port definition.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    name = "ecuda--baderlab",
    version = "2.0",
    license = "MIT",
    homepage = "https://github.com/BaderLab/ecuda",
    description = "STL-style C++ abstractions and containers for CUDA GPU programming",
    abi_surface = "header-only",
    compat_ring = 3,
    driver_binding = "hard",
    source = {
        url = "https://codeload.github.com/BaderLab/ecuda/tar.gz/refs/tags/v2.0",
        strip = 1,
    },
    dependencies = { "nvidia" },
    build = function(ctx)
        local srcInc = util.join(ctx.src, "include")
        local dstInc = util.join(ctx.prefix, "include")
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
