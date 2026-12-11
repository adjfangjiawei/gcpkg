-- boost-chrono 1.87.0 -- official modular Boost atomic port (boostorg/chrono).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/chrono",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/chrono/",
    description = "Boost.Chrono clocks and durations (header-only mode) (official boostorg/chrono atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/chrono/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/assert", "boost--boostorg/config", "boost--boostorg/core", "boost--boostorg/integer", "boost--boostorg/move", "boost--boostorg/mpl", "boost--boostorg/predef", "boost--boostorg/ratio", "boost--boostorg/static-assert", "boost--boostorg/system", "boost--boostorg/throw-exception", "boost--boostorg/type-traits", "boost--boostorg/typeof", "boost--boostorg/utility" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
