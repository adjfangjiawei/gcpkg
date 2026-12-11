-- libphonenumber--google 9.0.45 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "libphonenumber--google",
    version = "9.0.45",
    license = "Apache-2.0",
    homepage = "https://github.com/google/libphonenumber",
    description = "Google international phone number parsing, formatting, and validation C++ library",

    source = {
        url = "https://codeload.github.com/google/libphonenumber/tar.gz/refs/tags/v9.0.45",
        strip = 1,
    },
    dependencies = { "protobuf--protocolbuffers", "icu4c--unicode-org", "abseil", "boost--boostorg" },
    cmake = {
        source = "cpp",
        defines = {
            BUILD_SHARED_LIBS = "OFF",
            BUILD_TESTING = "OFF",
            BUILD_GEOCODER = "OFF",
            USE_BOOST = "ON",
            USE_ICU_REGEXP = "ON",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "phonenumber" },
        link_flags = { "-lpthread" },
    },
}
