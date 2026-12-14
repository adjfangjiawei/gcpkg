local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "vulkan_log",
        sources = { "log.c", "loader_environment.c" },
        cmake_package = "VulkanLog",
        cmake_target = "Vulkan::log",
        pc_name = "vulkan-log",
        description = "Vulkan-Loader logging & environment atom",
    }),
}
