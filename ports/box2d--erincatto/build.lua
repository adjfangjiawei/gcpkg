-- Box2D 3.1.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "box2d--erincatto",
    version = "3.1.0",
    license = "MIT",
    homepage = "https://box2d.org",
    description = "2D physics engine for games",
    source = {
        url = "https://codeload.github.com/erincatto/box2d/tar.gz/refs/tags/v3.1.0",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "box2d" },
        binaries = {},
    },
}
