-- gtest 1.15.2 -- zero-rebuild umbrella port composing atomic gtest-core + gtest-main.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "googletest--google/gtest",
    version = "1.15.2",
    license = "BSD-3-Clause",
    homepage = "https://google.github.io/googletest/",
    description = "GoogleTest unit-testing library (meta umbrella over gtest-core + optional gtest-main)",
    dependencies = { "googletest--google/gtest/core" },
}
