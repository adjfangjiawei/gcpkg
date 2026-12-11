-- py-dev-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "suites/py-dev",
    version = "1.0.0",
    license = "MIT",
    homepage = "https://docs.astral.sh/uv/",
    description = "Python developer tooling umbrella bundle (uv, ruff, pytest, black, mypy, isort, flake8, coverage)",
    dependencies = {  },
}
