-- ftxui 5.0.0 -- zero-conflict umbrella composing atomic ftxui-screen, ftxui-dom, ftxui-component.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "ftxui--arthursonzogni",
    version = "5.0.0",
    license = "MIT",
    homepage = "https://arthursonzogni.github.io/FTXUI/",
    description = "C++ functional terminal UI umbrella composing atomic ftxui-screen, ftxui-dom, and ftxui-component",
    dependencies = { "ftxui--arthursonzogni/screen", "ftxui--arthursonzogni/dom", "ftxui--arthursonzogni/component" },
}
