-- libphonenumber--google 9.0.45 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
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
