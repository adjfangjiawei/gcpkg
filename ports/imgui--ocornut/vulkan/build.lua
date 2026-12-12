-- imgui-vulkan 1.91.8 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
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
