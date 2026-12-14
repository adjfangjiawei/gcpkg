local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "vulkan_core",
        sources = { "loader.c" },
        cmake_package = "VulkanCore",
        cmake_target = "Vulkan::core",
        pc_name = "vulkan-core",
        description = "Vulkan-Loader core ICD/layer manager atom",
    }),
}
