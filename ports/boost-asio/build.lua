-- boost-asio 1.87.0 -- official modular Boost atomic port (boostorg/asio).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost-asio",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/asio/",
    description = "Boost.Asio asynchronous network and low-level I/O library (official boostorg/asio atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/asio/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost-align", "boost-array", "boost-assert", "boost-config", "boost-date-time", "boost-system", "boost-throw-exception" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
