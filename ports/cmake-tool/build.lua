-- cmake-tool -- thin umbrella alias to unified cmake[binary] (zero duplicate installs).
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "cmake-tool",
    version = "3.31.6",
    license = "BSD-3-Clause",
    homepage = "https://cmake.org",
    description = "Alias umbrella to unified cmake[binary] tool port",
    dependencies = { "cmake[binary]" },
}
