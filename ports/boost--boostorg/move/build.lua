-- boost-move 1.87.0 -- official modular Boost atomic port (boostorg/move).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/move",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/move/",
    description = "Boost.Move portable move semantics (official boostorg/move atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/move/tar.gz/refs/tags/boost-1.87.0",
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
