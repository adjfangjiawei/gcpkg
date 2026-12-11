-- soci 4.0.3 -- zero-rebuild umbrella port aggregating soci-core + soci-empty + soci-sqlite3.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "soci",
    version = "4.0.3",
    license = "BSL-1.0",
    homepage = "https://soci.sourceforge.net",
    description = "SOCI C++ database access umbrella (soci-core + soci-empty + soci-sqlite3)",
    dependencies = { "soci-core", "soci-empty", "soci-sqlite3" },
}
