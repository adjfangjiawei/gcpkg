-- boost-type-traits 1.87.0 -- official modular Boost atomic port (boostorg/type_traits).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/type-traits",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/type_traits/",
    description = "Boost.TypeTraits compile-time type introspection (official boostorg/type_traits atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/type_traits/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/config", "boost--boostorg/static-assert" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
