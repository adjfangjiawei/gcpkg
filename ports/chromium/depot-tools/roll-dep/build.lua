-- depot-tools-roll-dep -- atomic Chromium depot_tools entrypoint port (reuses depot-tools with zero duplication).
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium/depot-tools/roll-dep",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://chromium.googlesource.com/chromium/tools/depot_tools",
    description = "Chromium roll-dep DEPS dependency revision roller",
    dependencies = { "chromium/depot-tools" },
}
