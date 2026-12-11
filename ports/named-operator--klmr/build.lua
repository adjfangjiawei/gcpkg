-- named-operator--klmr 0.0.2020-1966eb7 -- header-only gcpkg port definition.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.define {
    name = "named-operator--klmr",
    version = "0.0.2020-1966eb7",
    license = "Apache-2.0",
    homepage = "https://github.com/klmr/named-operator",
    description = "Header-only C++ named infix operators library",
    abi_surface = "header-only",

    source = {
        url = "https://codeload.github.com/klmr/named-operator/tar.gz/1966eb783d37",
        strip = 1,
    },
    dependencies = {},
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
