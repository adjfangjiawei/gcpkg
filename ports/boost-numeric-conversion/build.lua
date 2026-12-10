-- boost-numeric-conversion 1.87.0 -- official modular Boost atomic port (boostorg/numeric_conversion).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost-numeric-conversion",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/numeric_conversion/",
    description = "Boost.NumericConversion safe numeric casting (official boostorg/numeric_conversion atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/numeric_conversion/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost-config", "boost-conversion", "boost-core", "boost-mpl", "boost-preprocessor", "boost-throw-exception", "boost-type-traits" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
