-- sagemath--sagemath 10.10 -- umbrella meta-port.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "sagemath--sagemath",
    version = "10.10",
    license = "GPL-3.0-or-later",
    homepage = "https://www.sagemath.org",
    description = "SageMath open-source mathematics C/C++ CAS core ecosystem umbrella",
    dependencies = { "gmp--gmplib", "mpfr--gnu", "mpc--gnu", "ntl--libntl", "flint--flintlib", "givaro--linbox-team", "fflas-ffpack--linbox-team", "linbox--linbox-team", "eclib--johncremona", "ecl--embeddable-common-lisp", "bdwgc--ivmai", "brial--brial", "singular--singular", "libhomfly--miguelmarco", "giac--geogebra" },
}
