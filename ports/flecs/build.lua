-- Flecs 4.0.4 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "flecs",
    version = "4.0.4",
    license = "MIT",
    homepage = "https://www.flecs.dev",
    description = "Fast Entity Component System (ECS) for C and C++",
    source = {
        url = "https://codeload.github.com/SanderMertens/flecs/tar.gz/refs/tags/v4.0.4",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "flecs" },
        binaries = {},
    },
}
