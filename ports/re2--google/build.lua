-- re2 2024-07-02 -- gcpkg port definition.
-- RE2 regex engine on the external abseil port (find_package(absl)).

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
        "re2",
      },
      binaries = {},
    },
}
