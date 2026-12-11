-- angle-suite -- umbrella meta-port composing all atomic angle components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "angle--google/suite", version = "main", license = "BSD-3-Clause",
    homepage = "https://angleproject.org",
    description = "Modular Chromium ANGLE umbrella composing atomic common, translator, vulkan, glesv2, and egl",
    dependencies = { "angle--google/common" },
}
