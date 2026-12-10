-- libconfig 1.7.3 -- umbrella meta-port composing atomic libconfig-c + libconfig-cpp.

local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "libconfig",
    version = "1.7.3",
    license = "LGPL-2.1",
    homepage = "https://hyperrealm.github.io/libconfig/",
    description = "Structured configuration file parser (meta-port: libconfig-c + libconfig-cpp)",
    dependencies = { "libconfig-c", "libconfig-cpp" },
    exports = {
        includes = {},
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
