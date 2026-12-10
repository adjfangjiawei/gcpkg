-- depot-tools-autoninja -- atomic Chromium depot_tools entrypoint port (reuses depot-tools with zero duplication).
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "depot-tools-autoninja",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://chromium.googlesource.com/chromium/tools/depot_tools",
    description = "Chromium autoninja smart parallel Ninja/Siso launcher",
    dependencies = { "depot-tools" },
}
