-- armadillo 14.2.3 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "armadillo--conradsnicta",
    version = "14.2.3",
    license = "Apache-2.0",
    homepage = "https://arma.sourceforge.net",
    description = "Fast C++ library for linear algebra and scientific computing",
    source = {
        url = "https://downloads.sourceforge.net/project/arma/armadillo-14.2.3.tar.xz",
        strip = 1,
    },
    dependencies = { "openblas--openmathlib" },
    cmake = {
        configure_budget = 60,
        defines = {
            ALLOW_FLEXIBLAS_LINUX = "OFF",
            CMAKE_DISABLE_FIND_PACKAGE_HDF5 = "ON",
            CMAKE_DISABLE_FIND_PACKAGE_ARPACK = "ON",
            CMAKE_DISABLE_FIND_PACKAGE_SuperLU = "ON",
            CMAKE_DISABLE_FIND_PACKAGE_MKL = "ON",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "armadillo" },
        binaries = {},
    },
}
