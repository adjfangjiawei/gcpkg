-- i2c-tools 4.4 -- zero-rebuild umbrella aggregating atomic libi2c + i2c-tools-cli.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "i2c-tools--kernel",
    version = "4.4",
    license = "GPL-2.0",
    homepage = "https://i2c.wiki.kernel.org",
    description = "I2C bus tools and libi2c suite (meta umbrella over libi2c + i2c-tools-cli)",
    dependencies = { "i2c-tools--kernel/lib" },
}
