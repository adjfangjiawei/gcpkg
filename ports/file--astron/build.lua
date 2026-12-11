-- file 5.46 -- zero-rebuild umbrella port aggregating atomic libmagic + file-cli.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "file--astron",
    version = "5.46",
    license = "BSD-2-Clause",
    homepage = "https://www.darwinsys.com/file/",
    description = "File type identification suite (meta umbrella over libmagic + file-cli)",
    dependencies = { "file--astron/libmagic" },
}
