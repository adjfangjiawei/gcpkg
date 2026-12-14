local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "vulkan_extensions",
        sources = {
            "dev_ext_trampoline.c",
            "phys_dev_ext.c",
            "unknown_function_handling.c",
            "generated/vk_loader_extensions.c",
        },
        cmake_package = "VulkanExtensions",
        cmake_target = "Vulkan::extensions",
        pc_name = "vulkan-extensions",
        description = "Vulkan-Loader extension trampoline & generated extension dispatch atom",
    }),
}
