-- leptonica--danbloomberg 1.87.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "leptonica--danbloomberg",
    version = "1.87.0",
    license = "BSD-2-Clause",
    homepage = "https://github.com/DanBloomberg/leptonica",
    description = "Leptonica C image processing and image analysis library",
    abi_surface = "c",
    source = {
        url = "https://codeload.github.com/DanBloomberg/leptonica/tar.gz/refs/tags/1.87.0",
        strip = 1,
    },
    dependencies = { "zlib--madler", "libpng--pnggroup", "libjpeg-turbo", "libtiff", "libwebp--webmproject" },
    cmake = {
        defines = {
            BUILD_PROG = "OFF",
            SW_BUILD = "OFF",
            BUILD_SHARED_LIBS = "OFF",
            ENABLE_OPENJPEG = "OFF",
            ENABLE_GIF = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "leptonica" },
        link_flags = { "-lm" },
    },
}
