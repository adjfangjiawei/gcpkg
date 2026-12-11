-- EnTT 3.14.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "entt--skypjack",
    version = "3.14.0",
    license = "MIT",
    homepage = "https://github.com/skypjack/entt",
    description = "Fast and reliable entity-component system (ECS) for modern C++",
    source = {
        url = "https://codeload.github.com/skypjack/entt/tar.gz/refs/tags/v3.14.0",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}
