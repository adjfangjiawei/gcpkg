-- libgudev 238 -- gcpkg port definition.
-- udev device enumeration on GLib; Meson build.

local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = {
        options = {},
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
        "@PREFIX@/include/gudev-1.0",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "gudev-1.0",
      },
      binaries = {},
    },
}
