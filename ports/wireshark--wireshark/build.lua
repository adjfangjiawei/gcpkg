-- wireshark--wireshark 5.0.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            BUILD_wireshark = "OFF",
            BUILD_tshark = "ON",
            ENABLE_QT5 = "OFF",
            ENABLE_QT6 = "OFF",
            ENABLE_LUA = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "wireshark", "wiretap", "wsutil" },
        binaries = { "@PREFIX@/bin" },
    },
}
