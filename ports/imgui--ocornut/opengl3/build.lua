-- imgui-opengl3 1.91.8 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "backends/imgui_impl_opengl3.h", dst = "imgui/backends/imgui_impl_opengl3.h" }, { src = "backends/imgui_impl_opengl3.cpp", dst = "imgui/backends/imgui_impl_opengl3.cpp" } },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}
