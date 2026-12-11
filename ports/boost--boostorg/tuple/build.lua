-- boost-tuple 1.87.0 -- official modular Boost atomic port (boostorg/tuple).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/tuple",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/tuple/",
    description = "Boost.Tuple fixed-size heterogeneous tuples (official boostorg/tuple atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/tuple/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/config", "boost--boostorg/core", "boost--boostorg/static-assert", "boost--boostorg/type-traits" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
