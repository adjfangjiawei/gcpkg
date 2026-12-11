-- boost-mpl 1.87.0 -- official modular Boost atomic port (boostorg/mpl).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/mpl",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/mpl/",
    description = "Boost.MPL template metaprogramming framework (official boostorg/mpl atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/mpl/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/config", "boost--boostorg/core", "boost--boostorg/predef", "boost--boostorg/preprocessor", "boost--boostorg/static-assert", "boost--boostorg/type-traits", "boost--boostorg/utility" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
