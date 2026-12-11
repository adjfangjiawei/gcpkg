-- boost-range 1.87.0 -- official modular Boost atomic port (boostorg/range).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/range",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/range/",
    description = "Boost.Range range algorithms and adaptors (official boostorg/range atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/range/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/array", "boost--boostorg/assert", "boost--boostorg/concept-check", "boost--boostorg/config", "boost--boostorg/conversion", "boost--boostorg/core", "boost--boostorg/detail", "boost--boostorg/iterator", "boost--boostorg/mpl", "boost--boostorg/optional", "boost--boostorg/preprocessor", "boost--boostorg/regex", "boost--boostorg/static-assert", "boost--boostorg/tuple", "boost--boostorg/type-traits", "boost--boostorg/utility" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
