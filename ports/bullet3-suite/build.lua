-- bullet3-suite 3.25 -- umbrella meta-port composing all 6 atomic Bullet3 libraries.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "bullet3-suite",
    version = "3.25",
    license = "Zlib",
    homepage = "https://pybullet.org",
    description = "Modular Bullet3 umbrella composing atomic LinearMath, BulletCollision, BulletDynamics, BulletSoftBody, BulletInverseDynamics, Bullet3Common",
    dependencies = { "bullet-linearmath", "bullet-collision", "bullet-dynamics" },
}
