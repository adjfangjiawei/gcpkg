-- sdl2-net 2.2.0 -- atomic SDL2 companion library port.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/SDL2" },
        libdirs = { "@LIBDIR@" },
        libs = { "SDL2_net" },
    },
}
