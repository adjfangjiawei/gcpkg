-- libheif 1.19.7 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
cmake = { defines = {} },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "heif" }, binaries = { "@PREFIX@/bin" } },
}
