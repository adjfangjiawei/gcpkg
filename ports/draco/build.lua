-- Google Draco 1.5.7 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "draco", version = "1.5.7", license = "Apache-2.0",
    homepage = "https://google.github.io/draco/",
    description = "Library for compressing and decompressing 3D geometric meshes and point clouds",
    source = { url = "https://codeload.github.com/google/draco/tar.gz/refs/tags/1.5.7", strip = 1 },
    dependencies = {}, cmake = { defines = {} },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "draco" }, binaries = { "@PREFIX@/bin" } },
}
