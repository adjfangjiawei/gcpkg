-- draco 1.5.7 -- zero-rebuild umbrella port aggregating atomic libdraco + draco-tools.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "draco--google",
    version = "1.5.7",
    license = "Apache-2.0",
    homepage = "https://google.github.io/draco/",
    description = "Google Draco 3D mesh/point-cloud compression suite (meta umbrella over libdraco + draco-tools)",
    dependencies = { "draco--google/lib" },
}
