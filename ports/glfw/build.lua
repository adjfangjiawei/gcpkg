-- GLFW 3.4 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "glfw",
    version = "3.4",
    license = "Zlib",
    homepage = "https://www.glfw.org",
    description = "Multi-platform library for OpenGL, OpenGL ES, Vulkan, window and input",
    source = {
        url = "https://codeload.github.com/glfw/glfw/tar.gz/refs/tags/3.4",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "glfw3" },
        binaries = {},
    },
}
