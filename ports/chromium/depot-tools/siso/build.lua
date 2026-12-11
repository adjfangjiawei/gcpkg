-- depot-tools-siso -- atomic Chromium depot_tools entrypoint port (reuses depot-tools with zero duplication).
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium/depot-tools/siso",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://chromium.googlesource.com/chromium/tools/depot_tools",
    description = "Chromium Siso next-generation Ninja-compatible build engine",
    dependencies = { "chromium/depot-tools" },
}
