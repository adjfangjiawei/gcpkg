-- lapack--reference-lapack/cblas 3.12.1 -- CBLAS C interface subport.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "lapack--reference-lapack/cblas",
    version = "3.12.1",
    license = "BSD-3-Clause",
    homepage = "https://netlib.org/blas/",
    description = "CBLAS C interface to BLAS (from Reference-LAPACK)",
    dependencies = { "lapack--reference-lapack" },
}
