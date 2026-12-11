-- volk 1.4.304 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "volk--zeux",
    version = "1.4.304",
    license = "MIT",
    homepage = "https://github.com/zeux/volk",
    description = "Meta loader for Vulkan API",
    source = {
        url = "https://codeload.github.com/zeux/volk/tar.gz/refs/tags/vulkan-sdk-1.4.304.0",
        strip = 1,
    },
    dependencies = { "vulkan-headers--khronosgroup" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "volk" },
        binaries = {},
    },
}
