-- boost-beast 1.87.0 -- official modular Boost atomic port (boostorg/beast).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost-beast",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/beast/",
    description = "Boost.Beast HTTP/1.1 and WebSocket library built on Boost.Asio (official boostorg/beast atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/beast/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost-asio", "boost-assert", "boost-bind", "boost-config", "boost-container", "boost-core", "boost-endian", "boost-intrusive", "boost-logic", "boost-mp11", "boost-optional", "boost-smart-ptr", "boost-static-assert", "boost-system", "boost-throw-exception", "boost-type-traits", "boost-utility" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
