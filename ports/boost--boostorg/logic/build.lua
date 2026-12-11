-- boost-logic 1.87.0 -- official modular Boost atomic port (boostorg/logic).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/logic",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/logic/",
    description = "Boost.Tribool three-state boolean logic (official boostorg/logic atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/logic/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/config", "boost--boostorg/core" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
