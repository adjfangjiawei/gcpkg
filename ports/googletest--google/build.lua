-- googletest 1.15.2 -- umbrella composing atomic gtest and gmock.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "googletest--google", version = "1.15.2", license = "BSD-3-Clause",
    homepage = "https://google.github.io/googletest/",
    description = "Modular GoogleTest umbrella composing atomic gtest and gmock",
    dependencies = { "googletest--google/gtest", "googletest--google/gmock" },
}
