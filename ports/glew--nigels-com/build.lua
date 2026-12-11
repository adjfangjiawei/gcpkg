-- glew 2.2.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "glew--nigels-com",
    version = "2.2.0",
    license = "BSD-3-Clause OR MIT",
    homepage = "http://glew.sourceforge.net",
    description = "The OpenGL Extension Wrangler Library",
    source = {
        url = "https://github.com/nigels-com/glew/releases/download/glew-2.2.0/glew-2.2.0.tgz",
        strip = 1,
    },
    dependencies = {  },
    cmake = { source = "build/cmake", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "GLEW" },
        binaries = {},
    },
}
