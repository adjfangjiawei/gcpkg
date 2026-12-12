-- suitesparse 7.14.1 -- Suite of sparse matrix algorithms (AMD, CAMD, COLAMD, CHOLMOD, UMFPACK, SPQR).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
            BUILD_STATIC_LIBS = "ON",
            SUITESPARSE_DEMOS = "OFF",
            SUITESPARSE_USE_CUDA = "OFF",
            SUITESPARSE_USE_OPENMP = "OFF",
            SUITESPARSE_USE_FORTRAN = "OFF",
            SUITESPARSE_ENABLE_PROJECTS = "suitesparse_config;amd;btf;camd;ccolamd;colamd;cholmod;cxsparse;klu;ldl;umfpack;spqr",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/suitesparse" },
        libdirs = { "@LIBDIR@" },
        libs = { "umfpack", "spqr", "cholmod", "klu", "btf", "cxsparse", "ldl", "ccolamd", "colamd", "camd", "amd", "suitesparseconfig" },
        link_flags = { "-lm", "-lpthread" },
    },
}
