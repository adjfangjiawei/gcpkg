-- boost-bind 1.87.0 -- official modular Boost atomic port (boostorg/bind).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/bind",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/bind/",
    description = "Boost.Bind generalized function argument binder (official boostorg/bind atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/bind/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/config", "boost--boostorg/core" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
