-- imgui-vulkan 1.91.8 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "imgui--ocornut/vulkan",
    version = "1.91.8",
    license = "MIT",
    homepage = "https://github.com/ocornut/imgui",
    description = "Dear ImGui Vulkan renderer backend (atomic component)",
    source = {
        url = "https://codeload.github.com/ocornut/imgui/tar.gz/refs/tags/v1.91.8",
        strip = 1,
    },
    dependencies = { "imgui--ocornut/core", "vulkan-headers--khronosgroup" },
    header = {
        headers = { { src = "backends/imgui_impl_vulkan.h", dst = "imgui/backends/imgui_impl_vulkan.h" }, { src = "backends/imgui_impl_vulkan.cpp", dst = "imgui/backends/imgui_impl_vulkan.cpp" } },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
