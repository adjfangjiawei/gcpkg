-- openexr 3.3.2 -- umbrella meta-port composing atomic OpenEXR components.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "openexr--academysoftwarefoundation",
    version = "3.3.2",
    license = "BSD-3-Clause",
    homepage = "https://openexr.com",
    description = "Modular OpenEXR umbrella composing atomic openexr-iex, openexr-ilmthread, openexr-core, and imath",
    dependencies = { "imath--academysoftwarefoundation", "openexr--academysoftwarefoundation/iex", "openexr--academysoftwarefoundation/ilmthread", "openexr--academysoftwarefoundation/core" },
}
