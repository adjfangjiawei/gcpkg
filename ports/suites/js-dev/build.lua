-- js-dev-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "suites/js-dev",
    version = "1.0.0",
    license = "MIT",
    homepage = "https://nodejs.org",
    description = "Self-contained JavaScript/TypeScript toolchain suite (nodejs, prettier, typescript, esbuild, biome)",
    dependencies = { "nodejs" },
}
