-- zopfli 1.0.3 -- zero-rebuild umbrella composing libzopfli + libzopflipng + zopfli-cli.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "zopfli--google",
    version = "1.0.3",
    license = "Apache-2.0",
    homepage = "https://github.com/google/zopfli",
    description = "Zopfli DEFLATE/gzip/zlib & PNG compression umbrella (libzopfli + libzopflipng + zopfli-cli)",
    dependencies = { "zopfli--google/libzopfli", "zopfli--google/libzopflipng", "zopfli--google/cli" },
}
