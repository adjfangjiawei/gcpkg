-- msdfgen-core 1.12.1 -- atomic msdfgen core SDF generator (zero deps!).
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "msdfgen-core" }, binaries = {} },
}
