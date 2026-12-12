-- mosquitto 2.0.20 -- gcpkg port definition.
-- MQTT client library; `tls` feature enables OpenSSL.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {},
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "mosquitto",
      },
      binaries = {},
    },
}
