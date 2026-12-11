-- bullet3 3.25 -- zero-conflict umbrella composing atomic Bullet3 component ports.
-- Installing atomic bullet-linearmath / bullet-collision first and then bullet3
-- reuses already-installed atomic components with zero recompilation or conflicts.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "bullet3--bulletphysics",
    version = "3.25",
    license = "Zlib",
    homepage = "https://pybullet.org",
    description = "Bullet 3D Physics SDK umbrella composing atomic bullet-linearmath, bullet-collision, bullet-dynamics (+ optional softbody/inversedynamics/3common)",
    dependencies = { "bullet--bulletphysics/linearmath", "bullet--bulletphysics/collision", "bullet--bulletphysics/dynamics" },
}
