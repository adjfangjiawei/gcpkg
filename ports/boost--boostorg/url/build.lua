-- boost-url 1.87.0 -- official modular Boost atomic port (boostorg/url).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/url",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/url/",
    description = "Boost.URL RFC 3986 URL parsing and manipulation (official boostorg/url atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/url/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/align", "boost--boostorg/assert", "boost--boostorg/config", "boost--boostorg/core", "boost--boostorg/mp11", "boost--boostorg/optional", "boost--boostorg/system", "boost--boostorg/throw-exception", "boost--boostorg/type-traits", "boost--boostorg/variant2" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
