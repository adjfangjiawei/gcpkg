-- libgpiod 2.3.2 -- gcpkg port definition.
-- GPIO character-device library; Meson build.

local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = {
        options = {},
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
        "gpiod",
      },
      binaries = {},
    },
}
