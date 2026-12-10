-- boost-lexical-cast 1.87.0 -- official modular Boost atomic port (boostorg/lexical_cast).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost-lexical-cast",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/lexical_cast/",
    description = "Boost.LexicalCast general literal text conversions (official boostorg/lexical_cast atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/lexical_cast/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost-config", "boost-container", "boost-core", "boost-integer", "boost-throw-exception", "boost-type-traits" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
