-- libconfig 1.7.3 -- umbrella meta-port composing atomic libconfig-c + libconfig-cpp.

local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "libconfig--hyperrealm",
    version = "1.7.3",
    license = "LGPL-2.1",
    homepage = "https://hyperrealm.github.io/libconfig/",
    description = "Structured configuration file parser (meta-port: libconfig-c + libconfig-cpp)",
    dependencies = { "libconfig-c--hyperrealm", "libconfig-cpp--hyperrealm" },
    exports = {
        includes = {},
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
