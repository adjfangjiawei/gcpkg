-- libtraceevent 1.8.4 -- gcpkg port definition.
-- ftrace event parser; Meson docs disabled (upstream requires asciidoc).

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
        "traceevent",
      },
      binaries = {},
    },
}
