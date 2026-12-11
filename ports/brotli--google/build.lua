-- brotli 1.1.0 -- zero-rebuild umbrella meta port composing brotli-common, brotli-dec, brotli-enc, and brotli-cli.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "brotli--google",
    version = "1.1.0",
    license = "MIT",
    homepage = "https://github.com/google/brotli",
    description = "Umbrella meta port composing atomic Brotli libraries (common/dec/enc) and optional CLI (zero rebuild)",
    dependencies = { "brotli--google/common", "brotli--google/dec", "brotli--google/enc" },
}
