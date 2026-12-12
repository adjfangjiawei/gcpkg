-- vulkan-headers 1.4.363.0 -- gcpkg port definition.
-- Khronos Vulkan-Headers: header/registry-only CMake install, feeds the loader.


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
      libs = {},
      binaries = {},
    },
}
