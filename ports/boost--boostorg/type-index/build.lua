-- boost-type-index 1.87.0 -- official modular Boost atomic port (boostorg/type_index).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/type-index",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/type_index/",
    description = "Boost.TypeIndex runtime/compile-time type info without RTTI (official boostorg/type_index atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/type_index/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/config", "boost--boostorg/container-hash", "boost--boostorg/core", "boost--boostorg/preprocessor", "boost--boostorg/throw-exception" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
