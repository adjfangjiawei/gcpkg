-- spirv-cross vulkan-sdk-1.3.296.0 -- umbrella composing all 7 atomic SPIRV-Cross libraries.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "spirv-cross--khronosgroup", version = "vulkan-sdk-1.3.296.0", license = "Apache-2.0",
    homepage = "https://github.com/KhronosGroup/SPIRV-Cross",
    description = "Modular SPIRV-Cross umbrella composing atomic core, glsl, hlsl, msl, cpp, reflect, and c API libraries",
    dependencies = { "spirv-cross-core--khronosgroup", "spirv-cross-glsl--khronosgroup" },
}
