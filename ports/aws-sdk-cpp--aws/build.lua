-- aws-sdk-cpp--aws 1.11.949 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "aws-sdk-cpp--aws",
    version = "1.11.949",
    license = "Apache-2.0",
    homepage = "https://github.com/aws/aws-sdk-cpp",
    description = "AWS SDK for C++ (core + modular service clients)",

    source = {
        url = "https://codeload.github.com/aws/aws-sdk-cpp/tar.gz/refs/tags/1.11.949",
        strip = 1,
    },
    dependencies = { "curl", "openssl", "zlib--madler" },
    cmake = {
        defines = {
            BUILD_ONLY = "core;s3",
            ENABLE_TESTING = "OFF",
            AUTORUN_UNIT_TESTS = "OFF",
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "aws-cpp-sdk-s3", "aws-cpp-sdk-core" },
        link_flags = { "-lpthread", "-ldl" },
    },
}
