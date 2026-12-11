-- vulkan-headers 1.4.363.0 -- gcpkg port definition.
-- Khronos Vulkan-Headers: header/registry-only CMake install, feeds the loader.


local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "vulkan--khronosgroup/headers",
    version = "1.4.363.0",
    description = "Khronos Vulkan API headers and registry",
    license = "Apache-2.0",
    homepage = "https://github.com/KhronosGroup/Vulkan-Headers",
    source = {
        url = "https://codeload.github.com/KhronosGroup/Vulkan-Headers/tar.gz/refs/tags/vulkan-sdk-1.4.363.0",
        sha256 = "4a078be12bef21cfebc09d878b77a63cff9d68f899254a0b00d0e37ef73e7f7e",
        strip = 1,
    },
    dependencies = {},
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
