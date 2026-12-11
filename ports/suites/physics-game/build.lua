-- physics-game-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "suites/physics-game",
    version = "1.0.0",
    license = "MIT",
    homepage = "https://box2d.org",
    description = "Modular umbrella bundle for game physics, ECS, math, and navmesh (box2d, bullet3, joltphysics, recastnavigation, entt, flecs, glm)",
    dependencies = {  },
}
