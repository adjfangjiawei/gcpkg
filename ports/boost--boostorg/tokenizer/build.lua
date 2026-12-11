-- boost-tokenizer 1.87.0 -- official modular Boost atomic port (boostorg/tokenizer).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.header {
    name = "boost--boostorg/tokenizer",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/tokenizer/",
    description = "Boost.Tokenizer string sequence tokenization (official boostorg/tokenizer atomic port)",
    source = {
        url = "https://codeload.github.com/boostorg/tokenizer/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/assert", "boost--boostorg/config", "boost--boostorg/iterator", "boost--boostorg/mpl", "boost--boostorg/throw-exception", "boost--boostorg/type-traits" },
    install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        ctx.exec({ "cp", "-a", util.join(ctx.src, "include") .. "/.", inc }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include" },
    },
}
