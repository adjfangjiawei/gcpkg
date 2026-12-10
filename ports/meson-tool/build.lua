-- meson-tool -- compatibility meta alias for unified `meson[system_python]` port (zero duplication).
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "meson-tool",
    version = "1.12.1",
    license = "Apache-2.0",
    homepage = "https://mesonbuild.com",
    description = "Compatibility alias for the unified `meson` build system port (fast host-python mode)",
    dependencies = { "meson[system_python]" },
}
