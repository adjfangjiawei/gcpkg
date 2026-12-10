-- brotli-suite 1.1.0 -- umbrella composing brotli-common, brotli-dec, brotli-enc.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "brotli-suite",
    version = "1.1.0",
    license = "MIT",
    homepage = "https://github.com/google/brotli",
    description = "Modular Brotli umbrella composing atomic brotli-common, brotli-dec, and brotli-enc",
    dependencies = { "brotli-common", "brotli-dec", "brotli-enc" },
}
