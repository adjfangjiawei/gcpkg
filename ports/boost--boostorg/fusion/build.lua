-- boost-fusion 1.87.0 -- official modular Boost atomic port (boostorg/fusion).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/fusion",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/fusion/",
    description = "Boost.Fusion heterogeneous tuple/sequence algorithms (official boostorg/fusion atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/fusion/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/config", "boost--boostorg/core", "boost--boostorg/function-types", "boost--boostorg/mpl", "boost--boostorg/preprocessor", "boost--boostorg/static-assert", "boost--boostorg/tuple", "boost--boostorg/type-traits", "boost--boostorg/typeof", "boost--boostorg/utility" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
