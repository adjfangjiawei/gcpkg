local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "vulkan_json",
        sources = { "loader_json.c", "settings.c" },
        use_cjson = true,
        cmake_package = "VulkanJson",
        cmake_target = "Vulkan::json",
        pc_name = "vulkan-json",
        description = "Vulkan-Loader JSON manifest & settings atom (backed by Store cJSON)",
    }),
}
