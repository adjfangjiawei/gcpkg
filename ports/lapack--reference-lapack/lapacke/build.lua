-- lapack--reference-lapack/lapacke 3.12.1 -- LAPACKE C interface subport.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "lapack--reference-lapack/lapacke",
    version = "3.12.1",
    license = "BSD-3-Clause",
    homepage = "https://netlib.org/lapack/",
    description = "LAPACKE standard C interface to LAPACK (from Reference-LAPACK)",
    dependencies = { "lapack--reference-lapack" },
}
