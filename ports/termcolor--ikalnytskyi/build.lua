-- termcolor 2.1.0 -- gcpkg port definition.
-- Header-only terminal colors; cstdint prelude fixes upstream uint8_t.

local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "include/termcolor", dst = "termcolor" },
          },
        include = "termcolor/termcolor.hpp",
        prelude = {
            "cstdint",
          },
        flags = {
            "-std=c++17",
          },
        license_files = {
            "LICENSE",
          },
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = {},
      binaries = {},
    },
}
