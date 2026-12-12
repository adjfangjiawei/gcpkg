-- portaudio 19.7.0 -- gcpkg port definition.
-- Portable audio I/O; `alsa` feature pulls the alsa-lib port.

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
        "portaudio",
      },
      binaries = {},
    },
}
