-- vulkan-sdk 1.3.296 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "vulkan--khronosgroup/sdk",
    version = "1.3.296",
    license = "Apache-2.0",
    homepage = "https://www.khronos.org/vulkan/",
    description = "Modular Vulkan development SDK umbrella bundle (headers, loader, spirv-cross, vma, volk)",
    dependencies = {  },
}
