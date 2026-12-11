-- Eclipse Paho MQTT C 1.3.14 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "paho-mqtt-c--eclipse-paho",
    version = "1.3.14",
    license = "EPL-2.0 OR BSD-3-Clause",
    homepage = "https://eclipse.dev/paho/",
    description = "Eclipse Paho MQTT C client library (sync and async)",
    source = {
        url = "https://codeload.github.com/eclipse-paho/paho.mqtt.c/tar.gz/refs/tags/v1.3.14",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "paho-mqtt3a", "paho-mqtt3c" },
        binaries = {},
    },
}
