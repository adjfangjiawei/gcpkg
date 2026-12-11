-- unity-test 2.6.1 -- zero-rebuild compatibility alias for `unity`.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "unity-test--throwtheswitch",
    version = "2.6.1",
    license = "MIT",
    homepage = "https://www.throwtheswitch.org/unity",
    description = "Compatibility alias for Unity embedded C unit testing framework (delegates to unity)",
    dependencies = { "unity--throwtheswitch" },
}
