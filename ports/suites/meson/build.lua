-- meson-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "suites/meson",
    version = "1.0.0",
    license = "Apache-2.0",
    homepage = "https://mesonbuild.com",
    description = "Self-contained Meson + Ninja + pkgconf build toolchain suite",
    dependencies = { "meson--mesonbuild[system_python]", "ninja--ninja-build", "pkgconf" },
}
