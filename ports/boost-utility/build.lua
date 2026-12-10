-- boost-utility 1.87.0 -- official modular Boost atomic port (boostorg/utility).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost-utility",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/utility/",
    description = "Boost.Utility base_from_member, string_view, noncopyable (official boostorg/utility atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/utility/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost-config", "boost-core", "boost-io", "boost-preprocessor", "boost-static-assert", "boost-throw-exception", "boost-type-traits" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
