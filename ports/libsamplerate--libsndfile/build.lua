-- libsamplerate 0.2.2 -- gcpkg port definition.
-- Secret Rabbit Code audio resampler.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {},
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "samplerate",
      },
      binaries = {},
    },
}
