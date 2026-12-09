-- Vulkan Memory Allocator 3.2.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "vma",
    version = "3.2.1",
    license = "MIT",
    homepage = "https://github.com/GPUOpen-LibrariesAndSDKs/VulkanMemoryAllocator",
    description = "Easy to integrate Vulkan memory allocation library",
    source = {
        url = "https://codeload.github.com/GPUOpen-LibrariesAndSDKs/VulkanMemoryAllocator/tar.gz/refs/tags/v3.2.1",
        strip = 1,
    },
    dependencies = {},
    headers = { { src = "include", dst = "include" } },
    exports = { includes = { "@PREFIX@/include" }, libdirs = {}, libs = {}, binaries = {} },
}
