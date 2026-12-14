local common = load_local("../_common.lua")
return {
    resolve_inputs = common.resolve_inputs,
    build = common.build_unit({
        lib_name = "vulkan_platform",
        sources = function(prof)
            if prof.os == "windows" then
                return { "loader_windows.c", "dirent_on_windows.c" }
            end
            return { "loader_linux.c" }
        end,
        cmake_package = "VulkanPlatform",
        cmake_target = "Vulkan::platform",
        pc_name = "vulkan-platform",
        description = "Vulkan-Loader OS platform abstraction atom",
    }),
}
