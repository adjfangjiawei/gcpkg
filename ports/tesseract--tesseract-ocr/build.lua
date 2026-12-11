-- tesseract--tesseract-ocr 5.5.5 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "tesseract--tesseract-ocr",
    version = "5.5.5",
    license = "Apache-2.0",
    homepage = "https://github.com/tesseract-ocr/tesseract",
    description = "Tesseract Open Source OCR Engine and C++ library",

    source = {
        url = "https://codeload.github.com/tesseract-ocr/tesseract/tar.gz/refs/tags/5.5.5",
        strip = 1,
    },
    dependencies = { "leptonica--danbloomberg", "libarchive", "curl" },
    cmake = {
        defines = {
            BUILD_TRAINING_TOOLS = "OFF",
            SW_BUILD = "OFF",
            BUILD_TESTS = "OFF",
            BUILD_SHARED_LIBS = "OFF",
            OPENMP_BUILD = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "tesseract" },
        binaries = { "@PREFIX@/bin" },
        link_flags = { "-lpthread", "-lm" },
    },
}
