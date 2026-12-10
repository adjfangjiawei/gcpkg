-- boost-exception 1.87.0 -- official modular Boost atomic port (boostorg/exception).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost-exception",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/exception/",
    description = "Boost.Exception rich exception transport (official boostorg/exception atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/exception/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost-assert", "boost-config", "boost-core", "boost-smart-ptr", "boost-throw-exception", "boost-tuple", "boost-type-traits" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
