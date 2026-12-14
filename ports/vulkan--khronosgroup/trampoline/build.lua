local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "vulkan_trampoline",
        sources = { "trampoline.c", "terminator.c", "extension_manual.c" },
        cmake_package = "VulkanTrampoline",
        cmake_target = "Vulkan::trampoline",
        pc_name = "vulkan-trampoline",
        description = "Vulkan-Loader trampoline/terminator dispatch atom",
    }),
}
