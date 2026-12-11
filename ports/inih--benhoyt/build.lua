-- inih r58 -- zero-rebuild umbrella port composing atomic libinih + inih-cpp.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "inih--benhoyt",
    version = "r58",
    license = "BSD-3-Clause",
    homepage = "https://github.com/benhoyt/inih",
    description = "Simple .INI file parser suite (meta umbrella over libinih + inih-cpp)",
    dependencies = { "inih--benhoyt/lib" },
}
