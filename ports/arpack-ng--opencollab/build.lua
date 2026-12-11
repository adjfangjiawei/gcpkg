-- arpack-ng 3.9.1 -- Large-scale eigenvalue problem solver (shared .so default for Fortran ABI safety).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "arpack-ng--opencollab",
    version = "3.9.1",
    license = "BSD-3-Clause",
    homepage = "https://github.com/opencollab/arpack-ng",
    description = "ARPACK-NG Fortran/C large-scale eigenvalue solver library",
    abi_surface = "c",
    compiler_policy = "gcc-only",
    source = {
        url = "https://codeload.github.com/opencollab/arpack-ng/tar.gz/refs/tags/3.9.1",
        strip = 1,
    },
    dependencies = { "gcc--gnu/gfortran", "openblas--openmathlib" },
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "ON",
            TESTS = "OFF",
            EXAMPLES = "OFF",
            ICB = "ON",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "arpack" },
        link_flags = { "-lm" },
    },
}
