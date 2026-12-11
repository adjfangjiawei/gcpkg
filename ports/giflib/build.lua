-- giflib 5.2.2 -- zero-rebuild umbrella port aggregating atomic libgif + giflib-tools.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "giflib",
    version = "5.2.2",
    license = "MIT",
    homepage = "https://sourceforge.net/projects/giflib/",
    description = "GIF image encoding/decoding suite (meta umbrella over libgif + giflib-tools)",
    dependencies = { "libgif--giflib" },
}
