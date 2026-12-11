-- libavif 1.2.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "libavif--aomediacodec",
    version = "1.2.0",
    license = "BSD-2-Clause",
    homepage = "https://github.com/AOMediaCodec/libavif",
    description = "Friendly, portable C implementation of the AV1 Image File Format (AVIF)",
    source = {
        url = "https://codeload.github.com/AOMediaCodec/libavif/tar.gz/refs/tags/v1.2.0",
        strip = 1,
    },
    dependencies = { "dav1d--videolan" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "avif" },
        binaries = { "@PREFIX@/bin" },
    },
}
