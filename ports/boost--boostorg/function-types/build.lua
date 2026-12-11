-- boost-function-types 1.87.0 -- official modular Boost atomic port (boostorg/function_types).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/function-types",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/function_types/",
    description = "Boost.FunctionTypes callable type traits (official boostorg/function_types atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/function_types/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/config", "boost--boostorg/core", "boost--boostorg/detail", "boost--boostorg/mpl", "boost--boostorg/preprocessor", "boost--boostorg/type-traits" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
