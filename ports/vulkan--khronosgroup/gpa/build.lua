local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "vulkan_gpa",
        sources = { "gpa_helper.c" },
        cmake_package = "VulkanGpa",
        cmake_target = "Vulkan::gpa",
        pc_name = "vulkan-gpa",
        description = "Vulkan-Loader GetProcAddr helper atom",
    }),
}
