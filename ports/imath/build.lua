-- Imath 3.1.12 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "imath", version = "3.1.12", license = "BSD-3-Clause",
    homepage = "https://imath.readthedocs.io",
    description = "C++ and Python library of 2D and 3D vector, matrix, and half-float math operations",
    source = { url = "https://codeload.github.com/AcademySoftwareFoundation/Imath/tar.gz/refs/tags/v3.1.12", strip = 1 },
    dependencies = {}, cmake = { defines = {} },
    exports = { includes = { "@PREFIX@/include", "@PREFIX@/include/Imath" }, libdirs = { "@LIBDIR@" }, libs = { "Imath" }, binaries = {} },
}
