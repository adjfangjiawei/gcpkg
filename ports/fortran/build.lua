-- fortran 14.2.0 -- Fortran toolchain umbrella (gfortran + fpm + build-rules).
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "fortran",
    version = "14.2.0",
    license = "GPL-3.0-with-GCC-exception",
    homepage = "https://fortran-lang.org",
    description = "Fortran toolchain umbrella (gfortran, fpm CLI, and fpm build-rules)",
    dependencies = { "gcc--gnu/gfortran", "fortran/fpm", "fortran/build-rules" },
}
