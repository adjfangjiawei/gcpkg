-- odb--codesynthesis 2.5.0 -- umbrella meta-port.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "odb--codesynthesis",
    version = "2.5.0",
    license = "GPL-2.0-only",
    homepage = "https://www.codesynthesis.com/products/odb/",
    description = "CodeSynthesis ODB C++ Object-Relational Mapping (ORM) umbrella",
    dependencies = { "odb--codesynthesis/libodb" },
}
