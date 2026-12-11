-- boost-uuid 1.87.0 -- official modular Boost atomic port (boostorg/uuid).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/uuid",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/uuid/",
    description = "Boost.UUID RFC 4122 / v4 / v7 UUID generator and parser (official boostorg/uuid atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/uuid/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/assert", "boost--boostorg/config", "boost--boostorg/container-hash", "boost--boostorg/core", "boost--boostorg/io", "boost--boostorg/predef", "boost--boostorg/throw-exception", "boost--boostorg/type-traits" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
