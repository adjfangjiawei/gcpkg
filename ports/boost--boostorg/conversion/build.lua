-- boost-conversion 1.87.0 -- official modular Boost atomic port (boostorg/conversion).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/conversion",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/conversion/",
    description = "Boost.Conversion polymorphic and numeric casts (official boostorg/conversion atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/conversion/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/assert", "boost--boostorg/config", "boost--boostorg/throw-exception", "boost--boostorg/typeof" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
