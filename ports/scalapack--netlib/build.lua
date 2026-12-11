-- scalapack 2.2.0 -- Scalable Linear Algebra PACKage (distributed MPI LAPACK).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "scalapack--netlib",
    version = "2.2.0",
    license = "BSD-3-Clause",
    homepage = "https://www.netlib.org/scalapack/",
    description = "ScaLAPACK distributed-memory high-performance linear algebra library",
    abi_surface = "c",
    compiler_policy = "gcc-only",
    source = {
        url = "https://www.netlib.org/scalapack/scalapack-2.2.0.tgz",
        strip = 1,
    },
    dependencies = { "gcc--gnu/gfortran", "lapack--reference-lapack" },
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "ON",
            BUILD_TESTING = "OFF",
            SCALAPACK_BUILD_TESTS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "scalapack" },
        link_flags = { "-lm" },
    },
}
