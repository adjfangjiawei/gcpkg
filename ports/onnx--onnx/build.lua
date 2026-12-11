-- onnx--onnx 1.23.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "onnx--onnx",
    version = "1.23.2",
    license = "Apache-2.0",
    homepage = "https://onnx.ai",
    description = "Open Neural Network Exchange (ONNX) C++ IR and model library",

    source = {
        url = "https://codeload.github.com/onnx/onnx/tar.gz/refs/tags/v1.23.2",
        strip = 1,
    },
    dependencies = { "protobuf--protocolbuffers" },
    cmake = {
        defines = {
            ONNX_BUILD_TESTS = "OFF",
            ONNX_BUILD_PYTHON = "OFF",
            ONNX_USE_PROTOBUF_SHARED_LIBS = "OFF",
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "onnx", "onnx_proto" },
        link_flags = { "-lpthread" },
    },
}
