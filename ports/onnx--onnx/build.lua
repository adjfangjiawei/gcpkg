-- onnx--onnx 1.23.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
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
