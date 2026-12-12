-- Vulkan Memory Allocator 3.2.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.header {
    headers = { { src = "include/vk_mem_alloc.h" } },
    exports = { includes = { "@PREFIX@/include" }, libdirs = {}, libs = {}, binaries = {} },
}
