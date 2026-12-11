-- cmake-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "suites/cmake",
    version = "1.0.0",
    license = "BSD-3-Clause",
    homepage = "https://cmake.org",
    description = "Self-contained CMake + Ninja + pkgconf (+ optional ccache) build toolchain suite",
    dependencies = { "cmake--kitware[binary]", "ninja--ninja-build", "pkgconf" },
}
