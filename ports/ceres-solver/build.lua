-- Ceres Solver 2.2.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "ceres-solver",
    version = "2.2.0",
    license = "BSD-3-Clause",
    homepage = "http://ceres-solver.org",
    description = "Large-scale non-linear least squares optimization library",
    source = {
        url = "https://codeload.github.com/ceres-solver/ceres-solver/tar.gz/refs/tags/2.2.0",
        strip = 1,
    },
    dependencies = { "eigen--libeigen" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/ceres/internal/miniglog" },
        libdirs = { "@LIBDIR@" },
        libs = { "ceres" },
        link_flags = { "-lpthread", "-lm" },
        binaries = {},
    },
}
