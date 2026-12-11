-- gsl 2.8 -- zero-rebuild umbrella port aggregating atomic libgsl + gsl-cli.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "gsl--gnu",
    version = "2.8",
    license = "GPL-3.0-or-later",
    homepage = "https://www.gnu.org/software/gsl/",
    description = "GNU Scientific Library suite (meta umbrella over libgsl + gsl-cli)",
    dependencies = { "gsl--gnu/lib" },
}
