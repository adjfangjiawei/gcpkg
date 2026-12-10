-- ftxui-suite 5.0.0 -- umbrella composing ftxui-screen, ftxui-dom, ftxui-component.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "ftxui-suite",
    version = "5.0.0",
    license = "MIT",
    homepage = "https://arthursonzogni.github.io/FTXUI/",
    description = "Modular FTXUI umbrella composing atomic ftxui-screen, ftxui-dom, and ftxui-component",
    dependencies = { "ftxui-screen", "ftxui-dom", "ftxui-component" },
}
