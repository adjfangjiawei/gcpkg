-- milvus-sdk-cpp--milvus-io 3.0.7 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "milvus-sdk-cpp--milvus-io",
    version = "3.0.7",
    license = "Apache-2.0",
    homepage = "https://github.com/milvus-io/milvus-sdk-cpp",
    description = "Official C++ SDK for the Milvus vector database",

    source = {
        url = "https://codeload.github.com/milvus-io/milvus-sdk-cpp/tar.gz/refs/tags/v3.0.7",
        strip = 1,
    },
    dependencies = { "protobuf--protocolbuffers", "nlohmann-json--nlohmann", "openssl", "zlib--madler" },
    cmake = {
        defines = {
            MILVUS_BUILD_TEST = "OFF",
            MILVUS_WITH_EXAMPLES = "OFF",
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "milvus_sdk" },
        link_flags = { "-lpthread" },
    },
}
