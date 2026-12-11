-- ranges-gpu--pdziepak 0.0.2020-a04c5f3 -- header-only gcpkg port definition.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    name = "ranges-gpu--pdziepak",
    version = "0.0.2020-a04c5f3",
    license = "Apache-2.0",
    homepage = "https://github.com/pdziepak/ranges-gpu",
    description = "Experimental C++ ranges library for CUDA GPU execution",
    abi_surface = "header-only",
    compat_ring = 3,
    driver_binding = "hard",
    source = {
        url = "https://codeload.github.com/pdziepak/ranges-gpu/tar.gz/a04c5f3992f3",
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
