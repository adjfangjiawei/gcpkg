-- minio-cpp--minio 1.0.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "minio-cpp--minio",
    version = "1.0.1",
    license = "Apache-2.0",
    homepage = "https://github.com/minio/minio-cpp",
    description = "Official MinIO S3-compatible object storage C++ client SDK",

    source = {
        url = "https://codeload.github.com/minio/minio-cpp/tar.gz/refs/tags/v1.0.1",
        strip = 1,
    },
    dependencies = { "curl", "openssl", "pugixml--zeux", "nlohmann-json--nlohmann", "zlib--madler" },
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
            MINIO_CPP_BUILD_EXAMPLES = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "miniocpp" },
        link_flags = { "-lpthread" },
    },
}
