-- boost-algorithm 1.87.0 -- official modular Boost atomic port (boostorg/algorithm).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/algorithm",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/algorithm/",
    description = "Boost.Algorithm string and general-purpose algorithms (official boostorg/algorithm atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/algorithm/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/array", "boost--boostorg/assert", "boost--boostorg/bind", "boost--boostorg/concept-check", "boost--boostorg/config", "boost--boostorg/core", "boost--boostorg/exception", "boost--boostorg/function", "boost--boostorg/iterator", "boost--boostorg/range", "boost--boostorg/regex", "boost--boostorg/static-assert", "boost--boostorg/throw-exception", "boost--boostorg/tuple", "boost--boostorg/type-traits", "boost--boostorg/unordered" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
