-- vulkan 1.4.363.0 -- gcpkg port definition.
-- Khronos Vulkan-Loader; depends on vulkan-headers and the managed cmake tool port.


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
        "vulkan",
      },
      binaries = {},
    },
}
