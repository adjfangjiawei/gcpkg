-- boost-algorithm 1.87.0 -- official modular Boost atomic port (boostorg/algorithm).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost-algorithm",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/algorithm/",
    description = "Boost.Algorithm string and general-purpose algorithms (official boostorg/algorithm atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/algorithm/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost-array", "boost-assert", "boost-bind", "boost-concept-check", "boost-config", "boost-core", "boost-exception", "boost-function", "boost-iterator", "boost-range", "boost-regex", "boost-static-assert", "boost-throw-exception", "boost-tuple", "boost-type-traits", "boost-unordered" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
