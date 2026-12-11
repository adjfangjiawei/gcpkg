-- bdwgc--ivmai 8.2.12 -- umbrella meta-port.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "bdwgc--ivmai",
    version = "8.2.12",
    license = "MIT",
    homepage = "https://www.hboehm.info/gc/",
    description = "Boehm-Demers-Weiser conservative garbage collector & libcord umbrella",
    dependencies = { "bdwgc--ivmai/gc", "bdwgc--ivmai/cord" },
}
