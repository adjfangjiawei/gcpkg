-- boost-iterator 1.87.0 -- official modular Boost atomic port (boostorg/iterator).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost-iterator",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/iterator/",
    description = "Boost.Iterator iterator facade and adaptors (official boostorg/iterator atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/iterator/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost-assert", "boost-concept-check", "boost-config", "boost-core", "boost-detail", "boost-function-types", "boost-fusion", "boost-mpl", "boost-optional", "boost-smart-ptr", "boost-static-assert", "boost-type-traits", "boost-utility" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
