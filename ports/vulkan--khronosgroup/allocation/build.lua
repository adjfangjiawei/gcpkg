local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "vulkan_allocation",
        sources = { "allocation.c" },
        cmake_package = "VulkanAllocation",
        cmake_target = "Vulkan::allocation",
        pc_name = "vulkan-allocation",
        description = "Vulkan-Loader allocation atom",
    }),
}
