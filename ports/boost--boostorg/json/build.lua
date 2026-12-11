-- boost-json 1.87.0 -- official modular Boost atomic port (boostorg/json).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/json",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/json/",
    description = "Boost.JSON fast portable JSON parser and serializer (header-only mode) (official boostorg/json atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/json/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/align", "boost--boostorg/assert", "boost--boostorg/config", "boost--boostorg/container", "boost--boostorg/core", "boost--boostorg/describe", "boost--boostorg/endian", "boost--boostorg/mp11", "boost--boostorg/system", "boost--boostorg/throw-exception" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
