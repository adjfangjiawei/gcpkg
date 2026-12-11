-- go-dev-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "suites/go-dev",
    version = "1.0.0",
    license = "BSD-3-Clause",
    homepage = "https://go.dev",
    description = "Self-contained Go development suite (golang + shfmt, yq, fzf, esbuild, delve, gopls)",
    dependencies = { "golang" },
}
