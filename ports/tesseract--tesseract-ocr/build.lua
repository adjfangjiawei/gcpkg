-- tesseract--tesseract-ocr 5.5.5 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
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
