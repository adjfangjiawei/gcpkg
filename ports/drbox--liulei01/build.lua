-- drbox--liulei01 0.0.2019-b5c76e0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "drbox--liulei01",
    version = "0.0.2019-b5c76e0",
    license = "BSD-2-Clause",
    homepage = "https://github.com/liulei01/DRBox",
    description = "DRBox C++ deep learning rotated object detection framework",

    source = {
        url = "https://codeload.github.com/liulei01/DRBox/tar.gz/b5c76e033c55",
        strip = 1,
    },
    dependencies = { "opencv", "boost--boostorg", "protobuf--protocolbuffers" },
    cmake = {
        defines = {
            BUILD_python = "OFF",
            BUILD_docs = "OFF",
            CPU_ONLY = "ON",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "caffe" },
        binaries = { "@PREFIX@/bin" },
    },
}
