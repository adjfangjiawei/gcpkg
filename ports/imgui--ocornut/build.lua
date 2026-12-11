-- imgui 1.91.8 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "imgui--ocornut",
    version = "1.91.8",
    license = "MIT",
    homepage = "https://github.com/ocornut/imgui",
    description = "Umbrella bundle for Dear ImGui core + optional platform/renderer backends",
    dependencies = { "imgui--ocornut/core" },
}
