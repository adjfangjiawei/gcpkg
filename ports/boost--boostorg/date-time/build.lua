-- boost-date-time 1.87.0 -- official modular Boost atomic port (boostorg/date_time).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/date-time",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/date_time/",
    description = "Boost.DateTime Gregorian and POSIX time library (official boostorg/date_time atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/date_time/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/algorithm", "boost--boostorg/assert", "boost--boostorg/config", "boost--boostorg/core", "boost--boostorg/io", "boost--boostorg/lexical-cast", "boost--boostorg/numeric-conversion", "boost--boostorg/range", "boost--boostorg/smart-ptr", "boost--boostorg/static-assert", "boost--boostorg/throw-exception", "boost--boostorg/tokenizer", "boost--boostorg/type-traits", "boost--boostorg/utility" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
