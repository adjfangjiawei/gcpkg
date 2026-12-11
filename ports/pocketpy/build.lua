-- pocketpy 2.2.0 -- zero-rebuild umbrella meta-port aggregating libpocketpy + pocketpy-cli.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "pocketpy",
    version = "2.2.0",
    license = "MIT",
    homepage = "https://pocketpy.dev",
    description = "Umbrella bundle for PocketPy (libpocketpy C11 library + pocketpy-cli interpreter)",
    dependencies = { "libpocketpy--pocketpy" },
}
