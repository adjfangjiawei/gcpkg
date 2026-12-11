-- libheif 1.19.7 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "libheif--strukturag", version = "1.19.7", license = "LGPL-3.0",
    homepage = "https://github.com/strukturag/libheif",
    description = "HEIF and AVIF image file format decoder and encoder",
    source = { url = "https://github.com/strukturag/libheif/releases/download/v1.19.7/libheif-1.19.7.tar.gz", strip = 1 },
    dependencies = { "x265--videolan", "dav1d--videolan" }, cmake = { defines = {} },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = { "heif" }, binaries = { "@PREFIX@/bin" } },
}
