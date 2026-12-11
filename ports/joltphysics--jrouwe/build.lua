-- joltphysics 5.2.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "joltphysics--jrouwe",
    version = "5.2.0",
    license = "MIT",
    homepage = "https://github.com/jrouwe/JoltPhysics",
    description = "Multi-core friendly 3D rigid body physics and collision detection library",
    source = {
        url = "https://codeload.github.com/jrouwe/JoltPhysics/tar.gz/refs/tags/v5.2.0",
        strip = 1,
    },
    dependencies = {  },
    cmake = { source = "Build", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "Jolt" },
        binaries = {},
    },
}
