-- boost-function 1.87.0 -- official modular Boost atomic port (boostorg/function).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/function",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/function/",
    description = "Boost.Function polymorphic function wrapper (official boostorg/function atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/function/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/assert", "boost--boostorg/bind", "boost--boostorg/config", "boost--boostorg/core", "boost--boostorg/throw-exception", "boost--boostorg/type-traits" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
