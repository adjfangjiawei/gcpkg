-- boost-iterator 1.87.0 -- official modular Boost atomic port (boostorg/iterator).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/iterator",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/iterator/",
    description = "Boost.Iterator iterator facade and adaptors (official boostorg/iterator atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/iterator/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/assert", "boost--boostorg/concept-check", "boost--boostorg/config", "boost--boostorg/core", "boost--boostorg/detail", "boost--boostorg/function-types", "boost--boostorg/fusion", "boost--boostorg/mpl", "boost--boostorg/optional", "boost--boostorg/smart-ptr", "boost--boostorg/static-assert", "boost--boostorg/type-traits", "boost--boostorg/utility" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
