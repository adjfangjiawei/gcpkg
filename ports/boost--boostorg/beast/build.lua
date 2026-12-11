-- boost-beast 1.87.0 -- official modular Boost atomic port (boostorg/beast).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/beast",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/beast/",
    description = "Boost.Beast HTTP/1.1 and WebSocket library built on Boost.Asio (official boostorg/beast atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/beast/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/asio", "boost--boostorg/assert", "boost--boostorg/bind", "boost--boostorg/config", "boost--boostorg/container", "boost--boostorg/core", "boost--boostorg/endian", "boost--boostorg/intrusive", "boost--boostorg/logic", "boost--boostorg/mp11", "boost--boostorg/optional", "boost--boostorg/smart-ptr", "boost--boostorg/static-assert", "boost--boostorg/system", "boost--boostorg/throw-exception", "boost--boostorg/type-traits", "boost--boostorg/utility" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
