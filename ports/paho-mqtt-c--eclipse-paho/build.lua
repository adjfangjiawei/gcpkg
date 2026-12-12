-- Eclipse Paho MQTT C 1.3.14 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "paho-mqtt3a", "paho-mqtt3c" },
        binaries = {},
    },
}
