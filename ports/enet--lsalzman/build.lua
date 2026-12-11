-- enet 1.3.18 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "enet--lsalzman",
    version = "1.3.18",
    license = "MIT",
    homepage = "http://enet.bespin.org",
    description = "Reliable UDP networking layer for multiplayer games and realtime apps",
    source = {
        url = "https://codeload.github.com/lsalzman/enet/tar.gz/refs/tags/v1.3.18",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@", "@LIBDIR@/static" },
        libs = { "enet" },
        binaries = {},
    },
}
