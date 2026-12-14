local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "vulkan_debug_utils",
        sources = { "debug_utils.c" },
        cmake_package = "VulkanDebugUtils",
        cmake_target = "Vulkan::debug_utils",
        pc_name = "vulkan-debug-utils",
        description = "Vulkan-Loader debug_utils messenger atom",
    }),
}
