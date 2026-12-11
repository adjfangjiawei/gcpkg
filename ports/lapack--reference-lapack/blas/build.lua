-- lapack--reference-lapack/blas 3.12.1 -- Reference BLAS subport.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "lapack--reference-lapack/blas",
    version = "3.12.1",
    license = "BSD-3-Clause",
    homepage = "https://netlib.org/blas/",
    description = "Reference BLAS Basic Linear Algebra Subprograms (from Reference-LAPACK)",
    dependencies = { "lapack--reference-lapack" },
}
