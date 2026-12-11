-- boost-optional 1.87.0 -- official modular Boost atomic port (boostorg/optional).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/optional",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/optional/",
    description = "Boost.Optional nullable value wrapper (official boostorg/optional atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/optional/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/assert", "boost--boostorg/config", "boost--boostorg/core", "boost--boostorg/detail", "boost--boostorg/move", "boost--boostorg/predef", "boost--boostorg/static-assert", "boost--boostorg/throw-exception", "boost--boostorg/type-traits", "boost--boostorg/utility" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
