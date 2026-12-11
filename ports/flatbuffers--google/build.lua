-- flatbuffers 24.3.25 -- zero-rebuild umbrella aggregating libflatbuffers + flatc.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "flatbuffers--google",
    version = "24.3.25",
    license = "Apache-2.0",
    homepage = "https://github.com/google/flatbuffers",
    description = "Memory-efficient serialization suite (meta umbrella over libflatbuffers + flatc)",
    dependencies = { "flatbuffers--google/lib" },
}
