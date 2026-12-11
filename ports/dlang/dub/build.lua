-- dlang/dub 1.43.0 -- D Language package and build manager CLI.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "dlang/dub",
    version = "1.43.0",
    license = "MIT",
    homepage = "https://dub.pm",
    description = "D Language package and build manager (provided by LDC2 toolchain)",
    dependencies = { "dlang/ldc" },
}
