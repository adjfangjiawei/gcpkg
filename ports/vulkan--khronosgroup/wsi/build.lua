local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "vulkan_wsi",
        sources = { "wsi.c" },
        cmake_package = "VulkanWsi",
        cmake_target = "Vulkan::wsi",
        pc_name = "vulkan-wsi",
        description = "Vulkan-Loader WSI integration atom",
    }),
}
