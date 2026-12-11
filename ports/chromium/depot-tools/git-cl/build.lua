-- depot-tools-git-cl -- atomic Chromium depot_tools entrypoint port (reuses depot-tools with zero duplication).
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium/depot-tools/git-cl",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://chromium.googlesource.com/chromium/tools/depot_tools",
    description = "Chromium git-cl Gerrit code-review workflow CLI",
    dependencies = { "chromium/depot-tools" },
}
