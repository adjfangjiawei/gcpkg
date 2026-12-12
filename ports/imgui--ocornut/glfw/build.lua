-- imgui-glfw 1.91.8 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "backends/imgui_impl_glfw.h", dst = "imgui/backends/imgui_impl_glfw.h" }, { src = "backends/imgui_impl_glfw.cpp", dst = "imgui/backends/imgui_impl_glfw.cpp" } },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
