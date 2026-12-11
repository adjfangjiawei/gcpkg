-- oneapi/dpl 2022.15.0 -- header-only gcpkg port definition.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    name = "oneapi/dpl",
    version = "2022.15.0",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://github.com/oneapi-src/oneDPL",
    description = "oneAPI DPC++ Library (oneDPL) parallel STL algorithms",
    abi_surface = "header-only",

    source = {
        url = "https://codeload.github.com/oneapi-src/oneDPL/tar.gz/refs/tags/oneDPL-release-2022.15.0",
        strip = 1,
    },
    dependencies = { "onetbb--oneapi-src" },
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
