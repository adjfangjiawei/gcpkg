-- boost-chrono 1.87.0 -- official modular Boost atomic port (boostorg/chrono).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost-chrono",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/chrono/",
    description = "Boost.Chrono clocks and durations (header-only mode) (official boostorg/chrono atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/chrono/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost-assert", "boost-config", "boost-core", "boost-integer", "boost-move", "boost-mpl", "boost-predef", "boost-ratio", "boost-static-assert", "boost-system", "boost-throw-exception", "boost-type-traits", "boost-typeof", "boost-utility" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
