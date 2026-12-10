-- boost-uuid 1.87.0 -- official modular Boost atomic port (boostorg/uuid).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost-uuid",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/uuid/",
    description = "Boost.UUID RFC 4122 / v4 / v7 UUID generator and parser (official boostorg/uuid atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/uuid/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost-assert", "boost-config", "boost-container-hash", "boost-core", "boost-io", "boost-predef", "boost-throw-exception", "boost-type-traits" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
