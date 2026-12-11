-- oneapi/dnn 3.14.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "oneapi/dnn",
    version = "3.14.2",
    license = "Apache-2.0",
    homepage = "https://github.com/oneapi-src/oneDNN",
    description = "oneAPI Deep Neural Network Library (oneDNN)",

    source = {
        url = "https://codeload.github.com/oneapi-src/oneDNN/tar.gz/refs/tags/v3.14.2",
        strip = 1,
    },
    dependencies = { "onetbb--oneapi-src" },
    cmake = {
        defines = {
            ONEDNN_LIBRARY_TYPE = "STATIC",
            ONEDNN_BUILD_TESTS = "OFF",
            ONEDNN_BUILD_EXAMPLES = "OFF",
            ONEDNN_CPU_RUNTIME = "TBB",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "dnnl" },
        link_flags = { "-lpthread", "-ldl", "-lm" },
    },
}
