-- OpenEXR 3.3.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "openexr", version = "3.3.2", license = "BSD-3-Clause",
    homepage = "https://openexr.com",
    description = "High dynamic-range (HDR) image file format library",
    source = { url = "https://codeload.github.com/AcademySoftwareFoundation/openexr/tar.gz/refs/tags/v3.3.2", strip = 1 },
    dependencies = { "imath", "zlib", "libdeflate" }, cmake = { defines = {} },
    exports = { includes = { "@PREFIX@/include", "@PREFIX@/include/OpenEXR" }, libdirs = { "@LIBDIR@" }, libs = { "OpenEXR", "OpenEXRCore", "OpenEXRUtil", "IlmThread", "Iex" }, binaries = { "@PREFIX@/bin" } },
}
