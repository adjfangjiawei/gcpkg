-- lac--baidu 2.1.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "lac--baidu",
    version = "2.1.0",
    license = "Apache-2.0",
    homepage = "https://github.com/baidu/lac",
    description = "Baidu LAC (Lexical Analysis of Chinese) C++ segmentation & NER library",

    source = {
        url = "https://codeload.github.com/baidu/lac/tar.gz/refs/tags/v2.1.0",
        strip = 1,
    },
    dependencies = {},
    cmake = {
        source = "c++",
        defines = {
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "lac" },
    },
}
