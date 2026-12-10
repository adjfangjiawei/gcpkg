-- depot-tools-vpython -- atomic Chromium depot_tools entrypoint port (reuses depot-tools with zero duplication).
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "depot-tools-vpython",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://chromium.googlesource.com/chromium/tools/depot_tools",
    description = "Chromium vpython3 isolated virtual Python runner",
    dependencies = { "depot-tools" },
}
