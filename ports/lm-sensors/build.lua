-- lm-sensors 3.6.0 -- umbrella meta-port composing atomic libsensors + sensors-cli.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "lm-sensors",
    version = "3.6.0",
    license = "GPL-2.0/LGPL-2.1",
    homepage = "https://hwmon.wiki.kernel.org/lm_sensors",
    description = "Hardware monitoring umbrella meta-port (libsensors + sensors-cli)",
    dependencies = { "libsensors", "sensors-cli" },
    exports = { includes = {}, libdirs = {}, libs = {}, binaries = {} },
}
